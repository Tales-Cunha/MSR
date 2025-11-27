#!/bin/bash
set -e

# Run coverage analysis in parallel Docker containers
# Each container processes a subset of PRs independently

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="$PROJECT_ROOT/coverage_analyzer/output"
NUM_CONTAINERS="${1:-4}"  # Default 4 parallel containers
TOTAL_LIMIT="${2:-50}"    # Default 50 PRs per container (250 total with 4 containers)

# Ensure cache directories exist on host
mkdir -p ~/.cache/coverage_analyzer/{repos,pip}

# Verify GitHub token is set
if [[ -z "$GITHUB_TOKEN" ]]; then
    echo "Error: GITHUB_TOKEN not set"
    exit 1
fi

# Build Docker image if needed
echo "Building Docker image..."
docker build -t coverage-analyzer:latest "$PROJECT_ROOT" > /dev/null 2>&1

# Create output directory
mkdir -p "$OUTPUT_DIR"

echo "Starting $NUM_CONTAINERS parallel Docker containers..."
echo "Each container will process $TOTAL_LIMIT PRs"
echo "Total: ~$((NUM_CONTAINERS * TOTAL_LIMIT)) PRs"
echo ""

# Start containers in background
container_ids=()
for i in $(seq 1 "$NUM_CONTAINERS"); do
    echo "[Container $i/$NUM_CONTAINERS] Starting..."
    
    container_id=$(docker run --rm -d \
        -v "$PROJECT_ROOT:/app" \
        -v ~/.cache/coverage_analyzer:/cache \
        -v "$OUTPUT_DIR:/app/coverage_analyzer/output" \
        -e "PIP_CACHE_DIR=/cache/pip" \
        -e "PYTHONPATH=/app" \
        -e "GITHUB_TOKEN=${GITHUB_TOKEN}" \
        --name "coverage-analyzer-$i" \
        coverage-analyzer:latest \
        python -m coverage_analyzer.main \
            --input /app/human/output/human_prs_test_detection.csv \
            --output-dir /app/coverage_analyzer/output \
            --limit "$TOTAL_LIMIT" \
            --workers 2 \
            --sampling-strategy sequential)
    
    container_ids+=("$container_id")
    echo "[Container $i/$NUM_CONTAINERS] Started: $container_id"
    sleep 2  # Stagger startup to avoid thundering herd
done

echo ""
echo "All containers started. Waiting for completion..."
echo ""

# Wait for all containers and show logs
failed_containers=0
for i in "${!container_ids[@]}"; do
    container_id="${container_ids[$i]}"
    container_num=$((i + 1))
    
    # Wait for container
    exit_code=$(docker wait "$container_id" 2>/dev/null || echo "1")
    
    if [ "$exit_code" -eq 0 ]; then
        echo "✅ [Container $container_num/$NUM_CONTAINERS] Completed successfully"
    else
        echo "❌ [Container $container_num/$NUM_CONTAINERS] Failed (exit code: $exit_code)"
        ((failed_containers++))
        # Show last 20 lines of logs
        echo "   Last logs:"
        docker logs "$container_id" 2>/dev/null | tail -20 | sed 's/^/   /'
    fi
done

echo ""
echo "=============================="
echo "SUMMARY"
echo "=============================="
echo "Successful containers: $((NUM_CONTAINERS - failed_containers))/$NUM_CONTAINERS"
if [ -f "$OUTPUT_DIR/pr_coverage_analysis.csv" ]; then
    line_count=$(wc -l < "$OUTPUT_DIR/pr_coverage_analysis.csv")
    data_rows=$((line_count - 1))
    echo "Total PR rows in output: $data_rows"
    # Count successful vs failed
    success_count=$(grep ",success," "$OUTPUT_DIR/pr_coverage_analysis.csv" 2>/dev/null | wc -l || echo "0")
    fail_count=$(grep ",test_failed," "$OUTPUT_DIR/pr_coverage_analysis.csv" 2>/dev/null | wc -l || echo "0")
    echo "Successful coverage runs: $success_count"
    echo "Failed coverage runs: $fail_count"
fi
echo "Output: $OUTPUT_DIR/pr_coverage_analysis.csv"
echo ""

exit $([[ $failed_containers -eq 0 ]] && echo 0 || echo 1)
