# Human PR GitHub API Analyzer

Simple Python tool to analyze human-created PRs using GitHub API and identify test file modifications with the same criteria as AI agent PRs.

## Features

- Loads ~1,400 human PRs from CSV
- Uses GitHub API to fetch commits and file changes
- Detects test frameworks (pytest, unittest, mock, hypothesis, nose) using import patterns
- Identifies test file modifications
- Batch processing with checkpoints
- **Rate limiting built-in** (5000 req/hr with automatic detection)
  - Monitors remaining requests and pauses if approaching limit
  - Handles 429 Too Many Requests responses
  - Timeout protection (15s per request)
- Detailed debug logging to track API calls and issues
- Error handling and recovery

## Setup

### 1. Install Dependencies

```bash
pip install -r requirements.txt
```

### 2. Configure GitHub Token

Copy `.env.example` to `.env` and add your GitHub token:

```bash
cp .env.example .env
# Edit .env and replace 'your_token_here' with your actual token
```

Get a token from: https://github.com/settings/tokens

**Scopes needed:**
- `public_repo` (for public repositories only)
- `repo` (for public and private repositories)

### 3. Prepare Input Data

The script expects `02_human_prs_python_repos.csv` in `/home/talescunha/Documents/MSR/notebooks/`

This CSV should have columns: `pr_id`, `pr_number`, `html_url`, `repo_url`, etc.

## Usage

```bash
python main.py
```

## Output

- `output/human_prs_test_detection.csv` - Main results with test analysis per PR
- `output/progress.log` - Processing progress
- `output/errors.log` - Any errors encountered

## Output CSV Columns

- `pr_id` - PR ID from dataset
- `pr_number` - PR number in repository
- `html_url` - GitHub PR URL
- `repo_url` - Repository URL
- `owner` - Repository owner
- `repo` - Repository name
- `test_files_modified` - Count of test files changed
- `test_frameworks` - Comma-separated list of frameworks detected
- `python_files_modified` - Total Python files changed
- `total_commits` - Number of commits in PR
- `test_additions` - Lines added in test files
- `test_deletions` - Lines deleted from test files
- `test_changes` - Total lines changed in test files
- `status` - success, no_tests, or error
- `error_message` - Error details if applicable

## Performance

- Batch size: 50 PRs
- Rate limit: ~1.4 requests/second (safe margin)
- Timeout per request: 15 seconds
- Automatic pause if rate limit approaching (<10 requests remaining)
- Expected time for 1,400 PRs: ~20-30 minutes with token (depending on PR size)

## Monitoring

The script creates detailed logs:
- `debug.log` - Full debug trace of all API calls and processing
- `progress.log` - Checkpoint progress markers
- `errors.log` - Any errors encountered

Monitor these to understand what's happening during the analysis.
