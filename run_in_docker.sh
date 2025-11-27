#!/bin/bash
# Docker runner script for coverage analyzer
# Usage: ./run_in_docker.sh [--limit 10] [--workers 4] [other args...]

set -e

# Docker image name
DOCKER_IMAGE="coverage-analyzer:latest"
PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Load environment variables from .env file if it exists
if [[ -f "$PROJECT_ROOT/.env" ]]; then
    export $(grep -v '^#' "$PROJECT_ROOT/.env" | xargs)
fi

# Check if Docker is installed
if ! command -v docker &> /dev/null; then
    echo "Error: Docker is not installed"
    exit 1
fi

# Build image if needed
if ! docker image inspect "$DOCKER_IMAGE" > /dev/null 2>&1; then
    echo "Building Docker image: $DOCKER_IMAGE"
    docker build -t "$DOCKER_IMAGE" "$PROJECT_ROOT" -f "$PROJECT_ROOT/Dockerfile"
fi

# Ensure cache directories exist on host
mkdir -p ~/.cache/coverage_analyzer/{repos,pip}

# Verify GitHub token is set
if [[ -z "$GITHUB_TOKEN" ]]; then
    echo "Warning: GITHUB_TOKEN not set. GitHub API will not work."
    echo "Set GITHUB_TOKEN in .env file or export it before running."
    GITHUB_TOKEN=""
fi

# Run container with mounted volumes
docker run --rm \
    -v "$PROJECT_ROOT:/app" \
    -v ~/.cache/coverage_analyzer:/cache \
    -v "$PROJECT_ROOT/coverage_analyzer/output:/app/coverage_analyzer/output" \
    -e "PIP_CACHE_DIR=/cache/pip" \
    -e "PYTHONPATH=/app" \
    -e "GITHUB_TOKEN=${GITHUB_TOKEN}" \
    "$DOCKER_IMAGE" \
    python -m coverage_analyzer.main \
        --input /app/human/output/human_prs_test_detection.csv \
        --output-dir /app/coverage_analyzer/output \
        "$@"
