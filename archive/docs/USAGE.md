# Coverage Analyzer - Quick Start

## Setup

1. **Set GitHub Token**:
```bash
cp .env.example .env
# Edit .env and add your GITHUB_TOKEN
nano .env
```

2. **Build Docker Image**:
```bash
docker build -t coverage-analyzer:latest .
```

## Usage

### Simple Run (Single Container)
```bash
# Run 5 PRs with 2 workers
./analyze.sh run 5 2

# Run 10 PRs with 4 workers
./analyze.sh run 10 4
```

### Parallel Run (Multiple Containers)
```bash
# Run 4 containers, 25 PRs each (100 total)
./analyze.sh parallel 4 25

# Run 8 containers, 50 PRs each (400 total)
./analyze.sh parallel 8 50
```

### Clean Up
```bash
./analyze.sh clean
```

## Output

Results saved to: `coverage_analyzer/output/pr_coverage_analysis.csv`

CSV contains:
- PR metadata (id, number, owner, repo, url)
- Test file path and status
- Coverage percentages (before/after)
- Coverage deltas
- Execution times
- Error messages if any

## How It Works

1. **GitHub Token**: Automatically loaded from `.env` - passes to all Docker containers
2. **Caching**: Repositories cached in `~/.cache/coverage_analyzer` for reuse
3. **Parallel**: Multiple containers can run simultaneously, sharing the cache
4. **Progress**: Real-time logging with emoji indicators (🔄 clone, ⬇️ install, 🧪 test, ✅ done)

## Timeline (per PR)

- Clone: ~1-5 seconds (first run) or cached
- Create venv: ~1 second
- Install deps: ~45 seconds (first time, then cached in venv)
- Run tests: ~5-10 seconds
- **Total**: ~50-60 seconds first time, ~10 seconds cached

## Benefits

✅ Parallelization: 4 containers × 25 PRs = ~150 seconds instead of 1500 seconds
✅ Caching: Repositories reused, pip dependencies cached
✅ Simple: One command instead of long docker flags
✅ Token safe: Loaded once from .env, not in CLI history

## Troubleshooting

**Token not found**: Check `.env` file exists and has `GITHUB_TOKEN=...`

**Container fails**: Check Docker logs: `docker logs coverage-analyzer-1`

**Slow clone**: Network dependent. First clone of large repos takes time. Try `./analyze.sh run 1 1` to test one PR first.

**Out of disk space**: Run `./analyze.sh clean` to remove old containers and cache
