#!/bin/bash
# Run AI Agents coverage analysis inside Docker
# Usage: ./run_ai_coverage_docker.sh [ai_only|coauthor] [limit] [workers] [--resume]

TYPE="${1:-ai_only}"
LIMIT="${2:-}"
WORKERS="${3:-6}"
RESUME_FLAG="${4:-}"

echo "=========================================="
echo " AI Agents Coverage Analysis (Docker)"
echo "=========================================="
echo "Type: $TYPE"
echo "Limit: ${LIMIT:-all}"
echo "Workers: $WORKERS"
echo "Resume: $([ -z "$RESUME_FLAG" ] && echo 'No (clean)' || echo 'Yes (append)')"
echo ""

# Check GITHUB_TOKEN
if [ -z "$GITHUB_TOKEN" ]; then
    echo "❌ ERROR: GITHUB_TOKEN not set"
    echo "   Run: export GITHUB_TOKEN=your_token"
    exit 1
fi

# Fix Docker volume permissions first
echo "[1/4] Fixing Docker volume permissions..."
mkdir -p ~/.cache/coverage_analyzer/{repos,pip}
chmod -R 777 ~/.cache/coverage_analyzer 2>/dev/null || sudo chmod -R 777 ~/.cache/coverage_analyzer 2>/dev/null || true
sudo chmod -R 777 /var/lib/docker/volumes/coverage-cache-repos/_data 2>/dev/null || true

# Build image if needed
echo "[2/4] Building Docker image..."
docker build -t coverage-analyzer . || exit 1

# Prepare command with cleanup fix (no --resume = clean CSV)
CMD="python -m ai_agents.run_coverage --type $TYPE --workers $WORKERS"
if [ -n "$LIMIT" ]; then
    CMD="$CMD --limit $LIMIT"
fi
if [ "$RESUME_FLAG" = "--resume" ]; then
    CMD="$CMD --resume"
fi

# Ensure output directory exists and is writable
mkdir -p "$(pwd)/coverage_analyzer/output"
chmod 777 "$(pwd)/coverage_analyzer/output" 2>/dev/null || true

echo "[3/4] Running coverage analysis..."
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
    -v ~/.cache/coverage_analyzer:/cache \
    coverage-analyzer \
    $CMD

DOCKER_EXIT=$?

echo ""

# Fix permissions if output was created by root inside container
OUTPUT_FILE="coverage_analyzer/output/${TYPE}_coverage_analysis.csv"
if [ -f "$OUTPUT_FILE" ]; then
    sudo chown $(id -u):$(id -g) "$OUTPUT_FILE" 2>/dev/null || true
    chmod 644 "$OUTPUT_FILE" 2>/dev/null || true
fi

echo "[4/4] Done!"
if [ $DOCKER_EXIT -eq 0 ]; then
    if [ -f "$OUTPUT_FILE" ]; then
        echo ""
        echo "✅ Success!"
        echo "Output: $OUTPUT_FILE"
        echo "Lines: $(wc -l < "$OUTPUT_FILE")"
    fi
else
    echo ""
    echo "❌ Docker command failed (exit code: $DOCKER_EXIT)"
    exit $DOCKER_EXIT
fi
