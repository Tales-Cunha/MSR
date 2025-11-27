#!/bin/bash
# Simple script to run coverage analyzer with proper Docker setup

set -e

# Load environment variables
if [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
fi

# Check if token is set
if [ -z "$GITHUB_TOKEN" ]; then
    echo "❌ Error: GITHUB_TOKEN not set. Please set it in .env or environment"
    exit 1
fi

# Default values
INPUT_FILE="${1:-human/output/human_prs_test_detection.csv}"
OUTPUT_DIR="${2:-coverage_analyzer/output}"
LIMIT="${3:-5}"
WORKERS="${4:-2}"

echo "🚀 Starting coverage analyzer"
echo "   Input: $INPUT_FILE"
echo "   Output: $OUTPUT_DIR"
echo "   PRs to process: $LIMIT"
echo "   Workers: $WORKERS"
echo ""

# Run Docker container with token
docker run --rm \
  -v ~/.cache/coverage_analyzer:/cache \
  -v "$(pwd)/$INPUT_FILE:/input.csv" \
  -e GITHUB_TOKEN="$GITHUB_TOKEN" \
  coverage-analyzer:latest \
  python -m coverage_analyzer.main \
    --input /input.csv \
    --output-dir /app/coverage_analyzer/output \
    --limit "$LIMIT" \
    --workers "$WORKERS"

echo ""
echo "✅ Analysis complete!"
echo "Results saved to: $OUTPUT_DIR/pr_coverage_analysis.csv"
