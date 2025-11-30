# Multi-stage Dockerfile for coverage analysis
# Base stage: Python with git and common tools
FROM python:3.12-slim as base

# Install git, build tools, and common system dependencies for Python packages
RUN apt-get update && apt-get install -y --no-install-recommends \
    git \
    curl \
    ca-certificates \
    build-essential \
    python3-venv \
    # Common dependencies for Python packages with C extensions
    libpq-dev \
    libffi-dev \
    libssl-dev \
    libxml2-dev \
    libxslt1-dev \
    libcurl4-openssl-dev \
    zlib1g-dev \
    libjpeg-dev \
    libpng-dev \
    # Rust toolchain for packages like cryptography, pydantic-core
    rustc \
    cargo \
    # Additional utilities
    pkg-config \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app

# Development stage: includes test framework dependencies
FROM base as devel

# Install common test frameworks and coverage tools
RUN pip install --no-cache-dir \
    pytest \
    unittest2 \
    nose \
    hypothesis \
    coverage \
    tox

# Production stage: slim with only essential tools
FROM base as production

# Install minimal test framework support and CLI tools
RUN pip install --no-cache-dir \
    pytest \
    coverage \
    tqdm \
    requests \
    python-dotenv

# Runtime stage: final image for execution
FROM production as runtime

# Set environment variables
ENV PIP_CACHE_DIR=/cache/pip
ENV PIP_NO_INPUT=1
ENV PYTHONUNBUFFERED=1

# Create cache directories with proper permissions
RUN mkdir -p /cache/pip /cache/repos /workspace && \
    chmod -R 777 /cache

# Copy project code into container
COPY coverage_analyzer /app/coverage_analyzer
COPY human /app/human
COPY shared /app/shared
COPY ai_agents /app/ai_agents

# Add /app to Python path so coverage_analyzer module is found
ENV PYTHONPATH=/app:$PYTHONPATH

VOLUME /cache/repos
VOLUME /cache/pip
VOLUME /workspace

WORKDIR /workspace

# Create entrypoint script that handles UID/GID mapping
RUN echo '#!/bin/bash\n\
set -e\n\
# Ensure cache directories have correct permissions\n\
if [ -d /cache/repos ]; then chmod -R 777 /cache/repos; fi\n\
if [ -d /cache/pip ]; then chmod -R 777 /cache/pip; fi\n\
# Execute the passed command\n\
exec "$@"' > /entrypoint.sh && chmod +x /entrypoint.sh

ENTRYPOINT ["/entrypoint.sh"]

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD python -c "import subprocess; subprocess.run(['python', '-m', 'coverage', '--version'], check=True)"

# Default command
CMD ["python", "-m", "coverage_analyzer.main", "--help"]
