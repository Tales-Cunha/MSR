#!/bin/bash
# Check progress of coverage analysis
# Usage: ./check_progress.sh [ai_only|coauthor]

TYPE="${1:-coauthor}"
OUTPUT_FILE="coverage_analyzer/output/${TYPE}_coverage_analysis.csv"
LOG_FILE="coverage_analyzer/output/${TYPE}_execution.log"
PROGRESS_FILE="coverage_analyzer/output/${TYPE}_progress.txt"

echo "=========================================="
echo " Coverage Analysis Progress"
echo "=========================================="
echo ""

# Check if container is running
CONTAINER_STATUS=$(docker ps --filter "name=coverage-ai-$TYPE" --format "{{.Status}}" 2>/dev/null)
if [ -n "$CONTAINER_STATUS" ]; then
    echo "🟢 Container: RUNNING"
    echo "   Status: $CONTAINER_STATUS"
else
    echo "⚫ Container: NOT RUNNING"
fi
echo ""

# Show progress stats
if [ -f "$OUTPUT_FILE" ]; then
    LINES=$(wc -l < "$OUTPUT_FILE" 2>/dev/null || echo 0)
    SIZE=$(du -h "$OUTPUT_FILE" 2>/dev/null | cut -f1)
    LAST_MODIFIED=$(stat -c '%y' "$OUTPUT_FILE" 2>/dev/null | cut -d'.' -f1)
    
    echo "📊 Output: $OUTPUT_FILE"
    echo "   Lines: $LINES"
    echo "   Size: $SIZE"
    echo "   Last update: $LAST_MODIFIED"
    
    # Show last 3 entries
    echo ""
    echo "📝 Last 3 entries:"
    tail -3 "$OUTPUT_FILE" | cut -d',' -f1-4 | while read line; do
        echo "   $line"
    done
else
    echo "📊 Output: No data yet"
fi
echo ""

# Disk space
echo "💾 Disk space:"
echo "   Free: $(df -h /home | tail -1 | awk '{print $4}')"
echo "   Cache: $(du -sh ~/.cache/coverage_analyzer 2>/dev/null | cut -f1 || echo 'N/A')"
echo ""

# Log file info
if [ -f "$LOG_FILE" ]; then
    LOG_SIZE=$(du -h "$LOG_FILE" 2>/dev/null | cut -f1)
    LOG_LINES=$(wc -l < "$LOG_FILE" 2>/dev/null || echo 0)
    
    echo "📋 Log: $LOG_FILE"
    echo "   Size: $LOG_SIZE ($LOG_LINES lines)"
    echo ""
    echo "📜 Last 10 log lines:"
    echo "---"
    tail -10 "$LOG_FILE" 2>/dev/null | sed 's/^/   /'
    echo "---"
fi

echo ""
echo "=========================================="
echo "Commands:"
echo "  tail -f $LOG_FILE           # Follow logs"
echo "  docker logs -f coverage-ai-$TYPE  # Container logs"
echo "  docker stop coverage-ai-$TYPE     # Stop execution"
echo "=========================================="
