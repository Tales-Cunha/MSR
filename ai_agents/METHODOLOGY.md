# AI Agents & Coauthorship Analysis - Methodology

## Overview

This document describes the methodology for extracting and classifying AI Agent Pull Requests from the AIDev dataset, distinguishing between **AI-Only** and **Coauthored** contributions.

## Research Question Context

We want to compare test coverage practices across three groups:
1. **Human-Only PRs**: Traditional human-written code (from `human/` module)
2. **AI-Only PRs**: Code written entirely by AI agents (autonomous)
3. **Coauthored PRs**: Human commits with AI-generated code

## Data Source

**Dataset**: [hao-li/AIDev](https://huggingface.co/datasets/hao-li/AIDev) on HuggingFace

### Key Tables:
| Table | Description |
|-------|-------------|
| `pull_request.parquet` | AI Agent PRs with `agent` field |
| `pr_commits.parquet` | Commits with `author` and `committer` |
| `repository.parquet` | Repository metadata including `language` |
| `pr_commit_details.parquet` | File changes (filename, patch, additions) |

## Classification Methodology

### Step 1: Filter Python Repositories

```sql
SELECT pr.* 
FROM pull_request pr
JOIN repository r ON pr.repo_url = r.url
WHERE r.language = 'Python' AND pr.agent IS NOT NULL
```

Result: **7,191 PRs** across 597 Python repositories

### Step 2: Identify Bot/Agent Authors

We classify commit authors as "bot" or "human" based on patterns:

```python
def classify_author_type(author: str) -> str:
    author_lower = author.lower()
    
    # Bot patterns
    if "[bot]" in author_lower:
        return "bot"
    if author_lower in ["copilot", "github copilot"]:
        return "bot"
    if "cursor" in author_lower and "agent" in author_lower:
        return "bot"
    if "devin" in author_lower:
        return "bot"
    if author_lower == "cursoragent":
        return "bot"
    
    return "human"
```

**Known Bot Patterns**:
| Pattern | Agent | Example Authors |
|---------|-------|-----------------|
| `[bot]` suffix | Various | `devin-ai-integration[bot]`, `autofix-ci[bot]` |
| `copilot` | GitHub Copilot | `Copilot`, `GitHub Copilot` |
| `cursoragent` | Cursor | `cursoragent` |
| `devin` | Devin | `devin-ai-integration[bot]` |

### Step 3: Classify PRs by Authorship

For each PR, we analyze ALL commits and classify:

```python
def classify_pr(author_types: list) -> str:
    if all(t == 'bot' for t in author_types):
        return 'ai_only'      # 100% bot commits
    else:
        return 'coauthor'     # Any human commits = AI-assisted
```

**Key Insight**: All PRs in this dataset are tagged with an AI `agent` in the AIDev dataset. The classification distinguishes:

- **AI-Only**: The AI agent made ALL commits autonomously (e.g., Devin, Copilot Agent)
- **Coauthor**: Humans committed code that was generated/assisted by AI tools (e.g., OpenAI Codex, Claude)

## Classification Results

### Summary
| Type | Count | Percentage |
|------|-------|------------|
| AI-Only | 1,347 | 18.7% |
| Coauthor | 5,843 | 81.3% |
| **Total** | **7,190** | 100% |

### Breakdown by Agent

| Agent | Total | AI-Only | Coauthor | Notes |
|-------|-------|---------|----------|-------|
| **Devin** | 1,069 | 826 (77%) | 243 (23%) | Autonomous agent, high AI-Only rate |
| **Copilot** | 559 | 367 (66%) | 191 (34%) | Mix of agent and assisted |
| **Cursor** | 254 | 152 (60%) | 102 (40%) | Cursor Agent mode |
| **Claude_Code** | 100 | 2 (2%) | 98 (98%) | Mostly code assistance |
| **OpenAI_Codex** | 5,209 | 0 (0%) | 5,209 (100%) | Pure assistance, human commits |

### Interpretation

1. **Devin** is the most autonomous - 77% of PRs have only bot commits
2. **OpenAI Codex** is purely assistive - 100% coauthored (humans commit AI-generated code)
3. **Copilot/Cursor** have dual modes - some autonomous agent PRs, some assisted

## Pipeline Scripts

### 1. `explore_dataset.py`
**Purpose**: Exploratory analysis of AIDev dataset

**Usage**:
```bash
python ai_agents/explore_dataset.py
```

**Outputs** (in `ai_agents/output/`):
- `01_agents_overview.csv` - All agents and PR counts
- `02_python_ai_prs_by_agent.csv` - Python-specific breakdown
- `03_commit_author_patterns.csv` - Top author/committer patterns
- `03b_bot_author_patterns.csv` - Bot classification patterns
- `05_test_files_by_agent.csv` - Test file counts per agent
- `06_authorship_classification.csv` - Initial classification

### 2. `extract_ai_prs.py`
**Purpose**: Extract and classify PRs for GitHub API processing

**Usage**:
```bash
python ai_agents/extract_ai_prs.py
```

**Process**:
1. Query `pull_request.parquet` for Python repos with AI agents
2. Join with `pr_commits.parquet` to get all commits
3. Classify each commit author as bot/human
4. Aggregate to classify PR as ai_only/coauthor
5. Generate CSVs compatible with `human/` module

**Outputs** (in `ai_agents/output/`):
- `ai_only_prs.csv` - Full metadata for AI-Only PRs (1,347 PRs)
- `coauthor_prs.csv` - Full metadata for Coauthored PRs (5,843 PRs)
- `all_ai_prs_classified.csv` - Combined with classification
- `ai_only_for_github_api.csv` - Minimal for API processing
- `coauthor_for_github_api.csv` - Minimal for API processing
- `all_ai_for_github_api.csv` - Combined for API processing

### 3. `detect_tests.py`
**Purpose**: Detect test files in PRs via GitHub API

**Usage**:
```bash
# Process all PRs (AI-Only and Coauthor)
python ai_agents/detect_tests.py

# Process only AI-Only PRs
python ai_agents/detect_tests.py --type ai_only

# Process only Coauthored PRs
python ai_agents/detect_tests.py --type coauthor

# Limit for testing
python ai_agents/detect_tests.py --limit 100
```

**Process**:
1. Read PRs from `*_for_github_api.csv`
2. Query GitHub API for files changed in each PR
3. Identify test files using patterns (`test_*.py`, `*_test.py`, etc.)
4. Detect test frameworks (pytest, unittest, mock, hypothesis, nose)
5. Generate `*_test_detection.csv` for coverage analysis

**Features**:
- Resume capability (skips already-processed PRs)
- Rate limit monitoring
- Checkpoint saving every 100 PRs

**Outputs** (in `ai_agents/output/`):
- `ai_only_prs_test_detection.csv` - Test detection for AI-Only PRs
- `coauthor_prs_test_detection.csv` - Test detection for Coauthored PRs
- `all_ai_prs_test_detection.csv` - Combined results

### 4. `config.py`
**Purpose**: Configuration for AI agents module

Contains paths, API settings, and test framework patterns.

## Output File Schema

### `*_for_github_api.csv` (Input for detect_tests.py)
| Column | Type | Description |
|--------|------|-------------|
| pr_number | int | PR number in repository |
| repo_owner | str | GitHub organization/user |
| repo_name | str | Repository name |
| html_url | str | Full GitHub PR URL |
| agent | str | AI agent used (Copilot, Devin, etc.) |

### `*_prs.csv` (Full Metadata)
| Column | Type | Description |
|--------|------|-------------|
| pr_id | int | Unique PR ID |
| pr_number | int | PR number |
| repo_owner | str | GitHub organization |
| repo_name | str | Repository name |
| html_url | str | GitHub URL |
| agent | str | AI agent |
| authorship_type | str | ai_only or coauthor |
| pr_state | str | open/closed |
| pr_merged | bool | Was PR merged? |
| commit_count | int | Total commits |
| bot_commits | int | Commits from bots |
| human_commits | int | Commits from humans |

### `*_test_detection.csv` (Output from detect_tests.py)
| Column | Type | Description |
|--------|------|-------------|
| pr_number | int | PR number |
| html_url | str | GitHub URL |
| owner | str | Repository owner |
| repo | str | Repository name |
| agent | str | AI agent used |
| authorship_type | str | ai_only or coauthor |
| test_files_modified | int | Number of test files changed |
| test_frameworks | str | Comma-separated frameworks detected |
| python_files_modified | int | Total Python files changed |
| total_commits | int | Total commits in PR |
| test_additions | int | Lines added to test files |
| test_deletions | int | Lines deleted from test files |
| test_changes | int | Total lines changed in test files |
| status | str | success, no_tests, or error |
| error_message | str | Error details if status=error |

## Comparison with Human PRs

| Aspect | Human PRs | AI-Only PRs | Coauthored PRs |
|--------|-----------|-------------|----------------|
| Source | AIDev `human_pull_request` | AIDev `pull_request` (ai_only) | AIDev `pull_request` (coauthor) |
| Commits | 100% human | 100% bot | Mixed |
| Count | 1,402 (analyzed) | 1,347 | 5,843 |
| Test Detection | GitHub API | GitHub API | GitHub API |

## Running the Full Experiment

### Step 1: Extract and Classify PRs
```bash
cd /home/tales/Documents/msr
source venv/bin/activate
python ai_agents/extract_ai_prs.py
```

### Step 2: Detect Test Files via GitHub API
```bash
# This will take several hours due to rate limits (~7,000 PRs)
python ai_agents/detect_tests.py
```

The script will:
- Save checkpoints every 100 PRs
- Pause when rate limit is near
- Resume from where it left off

### Step 3: Run Coverage Analysis
After test detection, PRs with tests can be analyzed using `coverage_analyzer/`:

```bash
# Format similar to human PRs
python coverage_analyzer/main.py \
    --input ai_agents/output/ai_only_prs_test_detection.csv \
    --output ai_agents/output/ai_only_coverage_results.csv
```

## Next Steps

1. **Run test detection** via GitHub API for AI PRs
2. **Execute coverage analysis** using `coverage_analyzer/`
3. **Compare results** across three groups:
   - Human-Only: How often do humans write tests?
   - AI-Only: Do autonomous agents include tests?
   - Coauthor: Does AI assistance affect test coverage?
