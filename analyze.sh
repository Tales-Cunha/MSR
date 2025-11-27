#!/bin/bash
# Master script for running coverage analyzer
# Supports both single and parallel execution with proper token handling

set -e

# Load environment
if [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
fi

if [ -z "$GITHUB_TOKEN" ]; then
    echo "❌ GITHUB_TOKEN not set"
    exit 1
fi

# Command
CMD="${1:-help}"

case "$CMD" in
    run)
        # Single container execution
        LIMIT="${2:-10}"
        WORKERS="${3:-2}"
        ALL_PRS="${4:-}"  # Optional: pass "all" to process all PRs
        LOG_FILE="coverage_analyzer/output/run_$(date +%s).log"
        mkdir -p coverage_analyzer/output
        
        ALL_PRS_FLAG=""
        if [ "$ALL_PRS" = "all" ]; then
            ALL_PRS_FLAG="--all-prs"
        fi
        
        echo "🚀 Running analyzer (single container)"
        echo "   PRs: $LIMIT | Workers: $WORKERS | All PRs: $([[ -z $ALL_PRS_FLAG ]] && echo 'No (verified only)' || echo 'Yes (all 1402)')"
        echo "   Log: $LOG_FILE"
        
        docker run --rm \
          -v "$(pwd):/app" \
          -v ~/.cache/coverage_analyzer:/cache \
          -e GITHUB_TOKEN="$GITHUB_TOKEN" \
          -e PYTHONPATH=/app \
          coverage-analyzer:latest \
          bash -c "python -m coverage_analyzer.main \
            --input /app/human/output/human_prs_test_detection.csv \
            --output-dir /app/coverage_analyzer/output \
            --limit \"$LIMIT\" \
            --workers \"$WORKERS\" \
            $ALL_PRS_FLAG 2>&1" | tee "$LOG_FILE"
        ;;
    
    parallel)
        # Parallel containers
        CONTAINERS="${2:-4}"
        LIMIT_PER="${3:-25}"
        ALL_PRS="${4:-}"  # Optional: pass "all" to process all PRs
        
        ALL_PRS_FLAG=""
        if [ "$ALL_PRS" = "all" ]; then
            ALL_PRS_FLAG="--all-prs"
        fi
        
        echo "🚀 Running analyzer ($CONTAINERS parallel containers)"
        echo "   PRs per container: $LIMIT_PER (total: ~$((CONTAINERS * LIMIT_PER)))"
        echo "   All PRs: $([[ -z $ALL_PRS_FLAG ]] && echo 'No (verified only)' || echo 'Yes (all 1402)')"
        
        mkdir -p ~/.cache/coverage_analyzer/{repos,pip}
        mkdir -p coverage_analyzer/output
        
        for i in $(seq 1 "$CONTAINERS"); do
            echo "[Container $i/$CONTAINERS] Starting..."
            docker run --rm -d \
              -v "$(pwd):/app" \
              -v ~/.cache/coverage_analyzer:/cache \
              -e GITHUB_TOKEN="$GITHUB_TOKEN" \
              -e PYTHONPATH=/app \
              --name "coverage-$i" \
              coverage-analyzer:latest \
              python -m coverage_analyzer.main \
                --input /app/human/output/human_prs_test_detection.csv \
                --output-dir /app/coverage_analyzer/output \
                --limit "$LIMIT_PER" \
                --workers 2 \
                $ALL_PRS_FLAG \
              > /dev/null
        done
        
        echo "Waiting for containers to finish..."
        for i in $(seq 1 "$CONTAINERS"); do
            docker wait "coverage-$i" > /dev/null 2>&1 || true
        done
        
        echo "✅ All containers finished"
        ;;
    
    clean)
        echo "🧹 Cleaning up..."
        docker system prune -f --volumes
        rm -rf ~/.cache/coverage_analyzer
        rm -f coverage_analyzer/output/pr_coverage_analysis.csv
        echo "✅ Cleaned"
        ;;
    
    *)
        echo "Usage: $0 <command> [args]"
        echo ""
        echo "Commands:"
        echo "  run [limit] [workers] [all]   Run analyzer in single container"
        echo "                                Default: 10 PRs, 2 workers, verified tests only"
        echo "                                Pass 'all' as 4th arg to process all 1,402 PRs"
        echo "  parallel [containers] [limit] [all] Run analyzer in parallel"
        echo "                                Default: 4 containers, 25 PRs each, verified tests only"
        echo "                                Pass 'all' as 4th arg to process all 1,402 PRs"
        echo "  clean                         Clean Docker and cache"
        echo ""
        echo "Examples:"
        echo "  $0 run 5 2                    # Process 5 verified PRs with 2 workers"
        echo "  $0 run 5 2 all                # Process 5 any PRs with 2 workers (find tests)"
        echo "  $0 parallel 4 25              # Run 4 containers × 25 verified PRs each (100 total)"
        echo "  $0 parallel 4 25 all          # Run 4 containers × 25 any PRs each (find tests)"
        ;;
esac
