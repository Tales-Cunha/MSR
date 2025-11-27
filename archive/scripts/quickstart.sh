#!/bin/bash
# Quick-start guide for coverage analyzer
# Run this to verify installation and do a minimal test

set -e

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"

echo "=================================="
echo "Coverage Analyzer Quick Start"
echo "=================================="
echo

# Check Python
echo "[1/4] Checking Python installation..."
if ! python3 --version &>/dev/null; then
    echo "ERROR: Python 3 not found"
    exit 1
fi
PYTHON_VERSION=$(python3 --version | awk '{print $2}')
echo "✓ Found Python $PYTHON_VERSION"
echo

# Check input CSV
echo "[2/4] Checking input data..."
if [ ! -f "$PROJECT_DIR/human_prs_test_detection.csv" ]; then
    echo "WARNING: human_prs_test_detection.csv not found"
    echo "Please ensure the CSV file exists in $PROJECT_DIR"
else
    CSV_ROWS=$(wc -l < "$PROJECT_DIR/human_prs_test_detection.csv")
    echo "✓ Found human_prs_test_detection.csv with $CSV_ROWS rows"
fi
echo

# Test imports
echo "[3/4] Testing core module imports..."
python3 -c "
import sys
sys.path.insert(0, '$PROJECT_DIR/..')
try:
    from coverage_analyzer.config import OUTPUT_CSV, CACHE_DIR
    from coverage_analyzer.git_manager import GitRepositoryManager
    from coverage_analyzer.coverage_runner import CoverageRunner
    from coverage_analyzer.pr_processor import PRCoverageAnalyzer
    print('✓ All core modules loaded successfully')
    print('  Output will be written to: $OUTPUT_CSV')
except ImportError as e:
    print(f'✗ Import failed: {e}')
    sys.exit(1)
" || exit 1
echo

# Show CLI help
echo "[4/4] Showing available commands..."
echo
cat << 'EOF'
Usage Examples:

  1. Dry-run (see what would be processed):
     python3 -m coverage_analyzer.main --input human_prs_test_detection.csv --limit 5 --dry-run

  2. Analyze first 10 PRs locally (requires pip install -r coverage_analyzer/requirements.txt):
     python3 -m coverage_analyzer.main --input human_prs_test_detection.csv --limit 10 --workers 2

  3. Docker execution (if Docker installed):
     ./run_in_docker.sh --limit 10 --workers 4

  4. See all options:
     python3 -m coverage_analyzer.main --help

Next Steps:
  1. Install dependencies (if not using Docker):
     pip3 install -r coverage_analyzer/requirements.txt

  2. Start with a small test run:
     python3 -m coverage_analyzer.main --limit 2 --dry-run

  3. Run actual analysis:
     python3 -m coverage_analyzer.main --limit 10 --workers 2

Documentation:
  See coverage_analyzer/README.md for detailed information.
EOF
echo
echo "=================================="
echo "Setup complete! Ready to analyze PRs."
echo "=================================="
