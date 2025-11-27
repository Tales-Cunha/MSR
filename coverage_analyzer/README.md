# Coverage Analyzer: Test Coverage Analysis for Python PRs

Automated system to analyze test coverage changes in Python pull requests by running `coverage.py` at strategic commits where test files are modified or created.

## Features

- **Automated Coverage Analysis**: Runs coverage.py at commits before and after test file changes
- **Docker Support**: Isolated execution in containers for reproducibility
- **Virtual Environment Management**: Per-commit venvs inside container to prevent dependency conflicts
- **Repository Caching**: LRU cache with automatic eviction to manage disk space
- **Parallel Processing**: Multi-worker concurrent PR analysis
- **Resume Capability**: Checkpoint recovery from interruptions
- **Comprehensive Reporting**: Detailed CSV output with coverage deltas, metrics, and error tracking

## Project Structure

```
coverage_analyzer/
├── __init__.py                 # Package initialization
├── config.py                   # Configuration, paths, constants
├── git_manager.py              # Repository cloning, checkout, cleanup
├── coverage_runner.py          # Coverage execution and parsing
├── pr_processor.py             # PR workflow orchestration
├── main.py                     # CLI entry point
├── requirements.txt            # Python dependencies
└── output/                     # Results directory
    ├── pr_coverage_analysis.csv  # Main output
    ├── errors.log                # Error logs
    ├── progress.log              # Per-worker statistics
    └── coverage_data/            # Optional preserved coverage JSON
```

## Installation

### Local Setup (Without Docker)

```bash
cd /path/to/msr
python -m venv .venv
source .venv/bin/activate
pip install -r coverage_analyzer/requirements.txt
```

### Docker Setup

No installation needed—Docker image is built on first run. Ensure Docker is installed:

```bash
docker --version
```

## Usage

### Local Execution

Analyze all PRs:
```bash
python -m coverage_analyzer.main \
    --input human_prs_test_detection.csv \
    --output-dir coverage_analyzer/output
```

Analyze first 10 PRs with 2 workers:
```bash
python -m coverage_analyzer.main \
    --input human_prs_test_detection.csv \
    --limit 10 \
    --workers 2
```

Dry-run (show what would be processed):
```bash
python -m coverage_analyzer.main \
    --input human_prs_test_detection.csv \
    --limit 5 \
    --dry-run
```

Resume from checkpoint:
```bash
python -m coverage_analyzer.main \
    --input human_prs_test_detection.csv \
    --resume
```

### Docker Execution

Build and run inside container:
```bash
./run_in_docker.sh --limit 10 --workers 4
```

Or manually:
```bash
docker build -t coverage-analyzer:latest .
docker run --rm \
    -v ~/.cache/coverage_analyzer/repos:/cache/repos \
    -v ~/.cache/coverage_analyzer/pip:/cache/pip \
    -v $(pwd)/coverage_analyzer/output:/app/coverage_analyzer/output \
    -e PIP_CACHE_DIR=/cache/pip \
    coverage-analyzer:latest \
    python -m coverage_analyzer.main --limit 10
```

## CLI Options

```
--input FILE              Input CSV with PR metadata (default: human_prs_test_detection.csv)
--output-dir DIR          Output directory (default: coverage_analyzer/output)
--limit N                 Max number of PRs to process (default: all)
--workers N               Number of parallel workers (default: 4)
--clone-timeout SECS      Git clone timeout (default: 300s)
--install-timeout SECS    pip install timeout (default: 600s)
--test-timeout SECS       Test execution timeout (default: 600s)
--cache-max-size GB       Maximum cache size (default: 50GB)
--min-disk-space GB       Minimum required disk space (default: 10GB)
--max-repo-size GB        Maximum repo size to clone (default: 5GB)
--use-docker              Use Docker for execution (experimental)
--resume                  Resume from last checkpoint
--dry-run                 Show what would be processed
--keep-coverage-data      Preserve raw coverage JSON files
--sampling-strategy STR   PR selection: sequential|random|recent-first (default: sequential)
```

## Output Format

### Main Output: `pr_coverage_analysis.csv`

Columns:
- `pr_id`: Pull request ID
- `pr_number`: PR number on GitHub
- `repo_owner`, `repo_name`: Repository identifiers
- `html_url`: Link to PR
- `test_file_path`: Path to test file relative to repo root
- `file_status`: "created" or "modified"
- `modification_sequence_number`: Sequence of test file changes
- `before_commit_sha`, `after_commit_sha`: Commits analyzed
- `before_line_coverage_percent`, `after_line_coverage_percent`: Coverage percentages
- `line_coverage_delta`: Change in coverage (%)
- `branch_coverage_percent`: Branch coverage (if enabled)
- `lines_covered_*`, `total_lines`: Absolute coverage numbers
- `python_version_detected`, `python_version_used`: Version info
- `test_framework_detected`, `test_framework_used`: Framework info
- `execution_time_seconds`: Total time for analysis
- `venv_creation_time_seconds`, `install_time_seconds`, `test_run_time_seconds`: Phase timings
- `clone_retry_attempts`: Number of git retry attempts
- `status`: success|clone_failed|install_failed|test_failed|timeout|parse_failed|disk_space_error
- `warnings`: partial_coverage|import_errors|skipped_tests|empty
- `error_message`: Error details if failed
- `timestamp`: When analysis ran

### Logs

- `errors.log`: Full error tracebacks
- `progress.log`: Per-worker statistics (success, failures, average times)
- `coverage_data/`: Optional raw coverage JSON files (if `--keep-coverage-data`)

## How It Works

### Architecture

1. **Repository Cloning** (`git_manager.py`)
   - Clone repos to `~/.cache/coverage_analyzer/repos/{owner}/{repo}` with LRU eviction
   - Exponential backoff retry (5s, 10s, 20s)
   - Semaphore-limited concurrency (2x workers)
   - Pre-flight disk space and repo size checks

2. **Coverage Execution** (`coverage_runner.py`)
   - Detect Python version from `pyproject.toml`, `setup.py`, `.python-version`
   - Detect test framework from `pytest.ini`, `tox.ini`, `setup.cfg`, `pyproject.toml`
   - Create per-commit venv (`.venv_cov_{sha[:8]}`) inside cloned repo
   - Install deps from `requirements.txt` or `requirements-dev.txt` with pip caching
   - Run `coverage run --branch -m pytest|unittest {test_file}`
   - Parse `coverage.json` for line/branch metrics
   - Detect import errors, skipped tests, empty runs

3. **PR Workflow** (`pr_processor.py`)
   - Fetch PR commits from GitHub API
   - Track test file creations and modifications
   - Schedule coverage runs at before/after commits
   - Support resume from checkpoint
   - Thread-safe CSV appending with file locks
   - Per-PR error logging

4. **Parallel Execution** (`main.py`)
   - `ProcessPoolExecutor` with per-worker `GitRepositoryManager`
   - Shared cache coordination via file locks
   - Periodic disk space validation
   - SIGINT/SIGTERM graceful shutdown
   - tqdm progress bar with ETA

### Execution Flow (Inside Container)

```
Input PR → Clone Repo (cached)
         → Fetch PR commits
         → For each test file:
             → Checkout "before" commit
             → Create venv → pip install → coverage run → parse
             → Checkout "after" commit
             → Create venv → pip install → coverage run → parse
             → Cleanup venv
         → Record results to CSV (thread-safe)
         → Next PR
```

## Performance Considerations

- **Single Run**: ~20-60s per PR depending on clone size and test duration
- **Caching**: Reuses cloned repos across runs; first run slowest
- **Parallelism**: 4 workers recommended for most setups; adjust per CPU cores
- **Docker Overhead**: ~5-10s container startup per PR (mitigated by reusing container)
- **Disk Space**: Typical cache grows to 20-40GB over ~100 PRs; enforced max 50GB

## Troubleshooting

### "Insufficient disk space"
```bash
# Check cache size
du -sh ~/.cache/coverage_analyzer/

# Clear old cache
rm -rf ~/.cache/coverage_analyzer/repos/*
```

### Clone timeouts
```bash
# Increase timeout
python -m coverage_analyzer.main --clone-timeout 600 --limit 10
```

### Import errors in coverage runs
Ensure `requirements.txt` is present in repo. Fallback to manual dependencies:
```bash
pip install pytest pytest-cov unittest2
```

### Docker image fails to build
```bash
# Clean and rebuild
docker rmi coverage-analyzer:latest
./run_in_docker.sh --limit 1  # Rebuild on first run
```

## Development

### Adding New Test Frameworks

Edit `coverage_runner.py` `detect_test_framework()`:
```python
if "myframework" in content:
    return "myframework", "myframework"
```

### Extending Metrics

Edit `CoverageRunner._parse_coverage_json()` to extract additional fields from `coverage.json`.

### Testing

```bash
# Test Git operations
python -c "from coverage_analyzer.git_manager import GitRepositoryManager; print('Git manager OK')"

# Test Coverage runner
python -c "from coverage_analyzer.coverage_runner import CoverageRunner; print('Coverage runner OK')"

# Test CLI help
python -m coverage_analyzer.main --help
```

## Future Enhancements

1. **Distributed Execution**: Add `--shard` / `--total-shards` for multi-machine runs
2. **Continuous Persistence**: `--continuous-save` mode for per-PR result files
3. **Smart Sampling**: Repository-balanced sampling when `--limit` specified
4. **WebUI Dashboard**: Real-time progress and results visualization
5. **Coverage Regression Alerts**: Flag when coverage drops > threshold

## License

Part of MSR project.

## References

- [coverage.py documentation](https://coverage.readthedocs.io/)
- [GitHub API](https://docs.github.com/en/rest)
- [pytest documentation](https://docs.pytest.org/)
