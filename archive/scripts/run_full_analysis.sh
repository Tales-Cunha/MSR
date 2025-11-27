#!/bin/bash
# Full coverage analysis with parallel Docker containers
# Optimized configuration for 359 PRs across multiple repositories

set -e

# Configuration
NUM_CONTAINERS=4        # Number of parallel Docker containers
TIMEOUT_HOURS=8         # Maximum runtime in hours
INPUT_FILE="human/output/human_prs_test_detection.csv"
OUTPUT_DIR="coverage_analyzer/output"
CACHE_DIR="/cache"

# Colors for output
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m' # No Color

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}  Coverage Analysis - Full Run${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Configuration:"
echo "  - Input file: $INPUT_FILE"
echo "  - Parallel containers: $NUM_CONTAINERS"
echo "  - Timeout: $TIMEOUT_HOURS hours"
echo "  - Output: $OUTPUT_DIR"
echo ""

# Check prerequisites
if [ ! -f "$INPUT_FILE" ]; then
    echo -e "${RED}Error: Input file not found: $INPUT_FILE${NC}"
    exit 1
fi

if [ ! -f ".env" ]; then
    echo -e "${RED}Error: .env file not found${NC}"
    exit 1
fi

# Load GitHub token
GITHUB_TOKEN=$(grep GITHUB_TOKEN .env | cut -d= -f2)
if [ -z "$GITHUB_TOKEN" ]; then
    echo -e "${RED}Error: GITHUB_TOKEN not found in .env${NC}"
    exit 1
fi

# Count PRs with test files
TOTAL_PRS=$(awk -F, 'NR>1 && $7>0 {count++} END {print count}' "$INPUT_FILE")
echo -e "Total PRs with test files: ${YELLOW}$TOTAL_PRS${NC}"
echo ""

# Create/clean output directories
mkdir -p "$OUTPUT_DIR/logs"
echo "Output directories ready"

# Build Docker image if needed
echo -e "${YELLOW}Building Docker image...${NC}"
docker build -t coverage-analyzer . 2>&1 | tail -5

# Calculate timeout in seconds
TIMEOUT_SECONDS=$((TIMEOUT_HOURS * 3600))

echo ""
echo -e "${GREEN}Starting analysis...${NC}"
echo "Start time: $(date)"
echo ""

# Run with Docker
docker run --rm \
    --name coverage-analyzer-main \
    -v "$CACHE_DIR:/cache" \
    -v "$(pwd)/$OUTPUT_DIR:/app/coverage_analyzer/output" \
    -v "$(pwd)/$INPUT_FILE:/workspace/input.csv" \
    -e GITHUB_TOKEN="$GITHUB_TOKEN" \
    -e PYTHONUNBUFFERED=1 \
    coverage-analyzer \
    timeout "$TIMEOUT_SECONDS" python -m coverage_analyzer.main \
        --input /workspace/input.csv \
        --workers "$NUM_CONTAINERS" \
        --all-prs \
    2>&1 | tee "$OUTPUT_DIR/execution.log"

echo ""
echo -e "${GREEN}========================================${NC}"
echo "End time: $(date)"
echo ""

# Show summary
if [ -f "$OUTPUT_DIR/pr_coverage_analysis.csv" ]; then
    TOTAL_RESULTS=$(wc -l < "$OUTPUT_DIR/pr_coverage_analysis.csv")
    SUCCESS=$(grep -c ",success," "$OUTPUT_DIR/pr_coverage_analysis.csv" 2>/dev/null || echo 0)
    FAILED=$(grep -c ",test_failed\|,install_failed\|,clone_failed" "$OUTPUT_DIR/pr_coverage_analysis.csv" 2>/dev/null || echo 0)
    
    echo -e "${GREEN}Results Summary:${NC}"
    echo "  - Total rows: $((TOTAL_RESULTS - 1))"
    echo "  - Successful: $SUCCESS"
    echo "  - Failed: $FAILED"
    echo "  - Output: $OUTPUT_DIR/pr_coverage_analysis.csv"
else
    echo -e "${RED}No results file generated${NC}"
fi
