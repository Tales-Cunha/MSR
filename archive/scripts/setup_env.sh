#!/bin/bash
set -e

# Create virtual environment if it doesn't exist
if [ ! -d ".venv" ]; then
    python3 -m venv .venv
    echo "Created virtual environment in .venv"
fi

# Activate virtual environment
source .venv/bin/activate

# Install dependencies
pip install -r coverage_analyzer/requirements.txt

echo "Environment setup complete. Activate with: source .venv/bin/activate"
