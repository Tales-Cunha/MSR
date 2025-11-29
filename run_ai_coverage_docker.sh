#!/bin/bash
# Run AI Agents coverage analysis inside Docker
# Usage: ./run_ai_coverage_docker.sh [ai_only|coauthor] [limit] [workers]

TYPE="${1:-ai_only}"
LIMIT="${2:-}"
WORKERS="${3:-6}"

echo "=========================================="
echo " AI Agents Coverage Analysis (Docker)"
echo "=========================================="
echo "Type: $TYPE"
echo "Limit: ${LIMIT:-all}"
echo "Workers: $WORKERS"
echo ""

# Check GITHUB_TOKEN
if [ -z "$GITHUB_TOKEN" ]; then
    echo "❌ ERROR: GITHUB_TOKEN not set"
    echo "   Run: export GITHUB_TOKEN=your_token"
    exit 1
fi

# Build image if needed
echo "[1/3] Building Docker image..."
docker build -t coverage-analyzer . || exit 1

# Prepare command
CMD="python -m ai_agents.run_coverage --type $TYPE --workers $WORKERS"
if [ -n "$LIMIT" ]; then
    CMD="$CMD --limit $LIMIT"
fi

# Ensure output directory exists and is writable
mkdir -p "$(pwd)/coverage_analyzer/output"
chmod 777 "$(pwd)/coverage_analyzer/output" 2>/dev/null || true

echo "[2/3] Running coverage analysis..."
echo "Command: $CMD"
echo ""

# Run container with all necessary mounts
# - /app/ai_agents/output: input CSVs (read-only)
# - /workspace/coverage_analyzer/output: output CSVs (read-write)
# - /cache/repos: git repository cache (persistent volume)
# - /cache/pip: pip cache (persistent volume)
docker run --rm \
    --name "coverage-ai-$TYPE" \
    -e GITHUB_TOKEN="$GITHUB_TOKEN" \
    -v "$(pwd)/ai_agents/output:/app/ai_agents/output:ro" \
    -v "$(pwd)/coverage_analyzer/output:/workspace/coverage_analyzer/output" \
    -v coverage-cache-repos:/cache/repos \
    -v coverage-cache-pip:/cache/pip \
    coverage-analyzer \
    $CMD

echo ""
echo "[3/3] Done!"

# Fix permissions if output was created by root inside container
OUTPUT_FILE="coverage_analyzer/output/${TYPE}_coverage_analysis.csv"
if [ -f "$OUTPUT_FILE" ]; then
    sudo chown $(id -u):$(id -g) "$OUTPUT_FILE" 2>/dev/null || true
    echo "Output: $OUTPUT_FILE"
    echo "Lines: $(wc -l < "$OUTPUT_FILE")"
fi
