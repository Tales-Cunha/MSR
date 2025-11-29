#!/usr/bin/env python3
"""
Exploratory analysis of the AIDev dataset to understand:
1. All unique AI agents
2. Number of PRs per agent in Python repos
3. Structure of pr_commits for authorship classification
4. Available fields in pr_commit_details for patches
"""

import duckdb
import pandas as pd
from pathlib import Path

# Output directory
OUTPUT_DIR = Path(__file__).parent / "output"
OUTPUT_DIR.mkdir(exist_ok=True)

# HuggingFace dataset base URL
HF_BASE = "hf://datasets/hao-li/AIDev"


def section(title: str):
    """Print section header."""
    print(f"\n{'='*80}")
    print(f" {title}")
    print(f"{'='*80}\n")


def explore_agents():
    """Identify all unique AI agents in the dataset."""
    section("1. UNIQUE AI AGENTS IN DATASET")
    
    query = f"""
    SELECT 
        agent,
        COUNT(*) as pr_count,
        COUNT(DISTINCT repo_url) as repo_count
    FROM '{HF_BASE}/pull_request.parquet'
    WHERE agent IS NOT NULL
    GROUP BY agent
    ORDER BY pr_count DESC
    """
    
    df = duckdb.query(query).to_df()
    print(f"Total unique agents: {len(df)}")
    print(f"\nAgents breakdown:")
    print(df.to_string(index=False))
    
    df.to_csv(OUTPUT_DIR / "01_agents_overview.csv", index=False)
    print(f"\n✓ Saved: 01_agents_overview.csv")
    
    return df


def explore_python_repos():
    """Count Python repositories and AI PRs in them."""
    section("2. PYTHON REPOSITORIES WITH AI AGENT PRs")
    
    query = f"""
    WITH python_repos AS (
        SELECT url, full_name, stars
        FROM '{HF_BASE}/repository.parquet'
        WHERE language = 'Python'
    )
    SELECT 
        pr.agent,
        COUNT(*) as pr_count,
        COUNT(DISTINCT pr.repo_url) as repo_count,
        SUM(CASE WHEN pr.merged_at IS NOT NULL THEN 1 ELSE 0 END) as merged_count
    FROM '{HF_BASE}/pull_request.parquet' as pr
    INNER JOIN python_repos as repo ON pr.repo_url = repo.url
    WHERE pr.agent IS NOT NULL
    GROUP BY pr.agent
    ORDER BY pr_count DESC
    """
    
    df = duckdb.query(query).to_df()
    print(f"Total AI PRs in Python repos: {df['pr_count'].sum()}")
    print(f"Total Python repos with AI PRs: {df['repo_count'].sum()}")
    print(f"\nBreakdown by agent:")
    print(df.to_string(index=False))
    
    df.to_csv(OUTPUT_DIR / "02_python_ai_prs_by_agent.csv", index=False)
    print(f"\n✓ Saved: 02_python_ai_prs_by_agent.csv")
    
    return df


def explore_pr_commits_structure():
    """Analyze pr_commits structure to understand authorship patterns."""
    section("3. PR_COMMITS STRUCTURE FOR AUTHORSHIP CLASSIFICATION")
    
    # Sample some commits to understand author patterns
    query = f"""
    SELECT 
        pc.author,
        pc.committer,
        COUNT(*) as commit_count,
        COUNT(DISTINCT pc.pr_id) as pr_count
    FROM '{HF_BASE}/pr_commits.parquet' as pc
    INNER JOIN '{HF_BASE}/pull_request.parquet' as pr ON pc.pr_id = pr.id
    WHERE pr.agent IS NOT NULL
    GROUP BY pc.author, pc.committer
    ORDER BY commit_count DESC
    LIMIT 50
    """
    
    df = duckdb.query(query).to_df()
    print(f"Top 50 author/committer patterns in AI Agent PRs:")
    print(df.to_string(index=False))
    
    df.to_csv(OUTPUT_DIR / "03_commit_author_patterns.csv", index=False)
    print(f"\n✓ Saved: 03_commit_author_patterns.csv")
    
    # Check for bot patterns
    section("3b. BOT PATTERNS IN COMMIT AUTHORS")
    
    query_bots = f"""
    SELECT 
        pc.author,
        COUNT(*) as commit_count,
        CASE 
            WHEN LOWER(pc.author) LIKE '%[bot]%' THEN 'bot_suffix'
            WHEN LOWER(pc.author) LIKE '%copilot%' THEN 'copilot'
            WHEN LOWER(pc.author) LIKE '%devin%' THEN 'devin'
            WHEN LOWER(pc.author) LIKE '%cursor%' THEN 'cursor'
            WHEN LOWER(pc.author) LIKE '%codex%' THEN 'codex'
            WHEN LOWER(pc.author) LIKE '%openai%' THEN 'openai'
            WHEN LOWER(pc.author) LIKE '%claude%' THEN 'claude'
            WHEN LOWER(pc.author) LIKE '%gpt%' THEN 'gpt'
            WHEN LOWER(pc.author) LIKE '%anthropic%' THEN 'anthropic'
            ELSE 'other'
        END as author_type
    FROM '{HF_BASE}/pr_commits.parquet' as pc
    INNER JOIN '{HF_BASE}/pull_request.parquet' as pr ON pc.pr_id = pr.id
    WHERE pr.agent IS NOT NULL
    GROUP BY pc.author
    ORDER BY commit_count DESC
    """
    
    df_bots = duckdb.query(query_bots).to_df()
    
    # Aggregate by author_type
    type_summary = df_bots.groupby('author_type').agg({
        'commit_count': 'sum',
        'author': 'count'
    }).rename(columns={'author': 'unique_authors'}).sort_values('commit_count', ascending=False)
    
    print(f"\nCommit author type distribution:")
    print(type_summary.to_string())
    
    df_bots.to_csv(OUTPUT_DIR / "03b_bot_author_patterns.csv", index=False)
    print(f"\n✓ Saved: 03b_bot_author_patterns.csv")
    
    return df


def explore_coauthorship_indicators():
    """Look for coauthorship indicators in commit messages and PR bodies."""
    section("4. COAUTHORSHIP INDICATORS")
    
    # Check for Co-authored-by patterns in commit messages
    query_coauthor_msg = f"""
    SELECT 
        COUNT(*) as total_commits,
        SUM(CASE WHEN LOWER(pc.message) LIKE '%co-authored-by%' THEN 1 ELSE 0 END) as coauthored_commits,
        SUM(CASE WHEN LOWER(pc.message) LIKE '%copilot%' THEN 1 ELSE 0 END) as copilot_mentioned,
        SUM(CASE WHEN LOWER(pc.message) LIKE '%cursor%' THEN 1 ELSE 0 END) as cursor_mentioned,
        SUM(CASE WHEN LOWER(pc.message) LIKE '%devin%' THEN 1 ELSE 0 END) as devin_mentioned,
        SUM(CASE WHEN LOWER(pc.message) LIKE '%codex%' THEN 1 ELSE 0 END) as codex_mentioned,
        SUM(CASE WHEN LOWER(pc.message) LIKE '%claude%' THEN 1 ELSE 0 END) as claude_mentioned,
        SUM(CASE WHEN LOWER(pc.message) LIKE '%gpt%' THEN 1 ELSE 0 END) as gpt_mentioned
    FROM '{HF_BASE}/pr_commits.parquet' as pc
    INNER JOIN '{HF_BASE}/pull_request.parquet' as pr ON pc.pr_id = pr.id
    WHERE pr.agent IS NOT NULL
    """
    
    df_msg = duckdb.query(query_coauthor_msg).to_df()
    print("Coauthorship indicators in COMMIT MESSAGES:")
    print(df_msg.T.to_string(header=False))
    
    # Check for AI mentions in PR bodies
    query_pr_body = f"""
    SELECT 
        COUNT(*) as total_prs,
        SUM(CASE WHEN LOWER(body) LIKE '%co-authored%' OR LOWER(body) LIKE '%coauthored%' THEN 1 ELSE 0 END) as coauthored_body,
        SUM(CASE WHEN LOWER(body) LIKE '%copilot%' THEN 1 ELSE 0 END) as copilot_body,
        SUM(CASE WHEN LOWER(body) LIKE '%cursor%' THEN 1 ELSE 0 END) as cursor_body,
        SUM(CASE WHEN LOWER(body) LIKE '%devin%' THEN 1 ELSE 0 END) as devin_body,
        SUM(CASE WHEN LOWER(body) LIKE '%codex%' THEN 1 ELSE 0 END) as codex_body,
        SUM(CASE WHEN LOWER(body) LIKE '%claude%' THEN 1 ELSE 0 END) as claude_body,
        SUM(CASE WHEN LOWER(body) LIKE '%gpt%' THEN 1 ELSE 0 END) as gpt_body,
        SUM(CASE WHEN LOWER(body) LIKE '%openai%' THEN 1 ELSE 0 END) as openai_body,
        SUM(CASE WHEN LOWER(body) LIKE '%generated by%' THEN 1 ELSE 0 END) as generated_by_body,
        SUM(CASE WHEN LOWER(body) LIKE '%ai generated%' OR LOWER(body) LIKE '%ai-generated%' THEN 1 ELSE 0 END) as ai_generated_body
    FROM '{HF_BASE}/pull_request.parquet'
    WHERE agent IS NOT NULL
    """
    
    df_body = duckdb.query(query_pr_body).to_df()
    print("\n\nCoauthorship indicators in PR BODIES:")
    print(df_body.T.to_string(header=False))
    
    return df_msg, df_body


def explore_pr_commit_details():
    """Check pr_commit_details structure for test file detection."""
    section("5. PR_COMMIT_DETAILS FOR TEST FILE DETECTION")
    
    # Sample filenames that look like test files
    query = f"""
    SELECT 
        pcd.filename,
        pcd.status,
        pcd.additions,
        pcd.deletions,
        LENGTH(pcd.patch) as patch_length
    FROM '{HF_BASE}/pr_commit_details.parquet' as pcd
    INNER JOIN '{HF_BASE}/pull_request.parquet' as pr ON pcd.pr_id = pr.id
    INNER JOIN '{HF_BASE}/repository.parquet' as repo ON pr.repo_url = repo.url
    WHERE pr.agent IS NOT NULL
        AND repo.language = 'Python'
        AND (
            pcd.filename LIKE '%test%' 
            OR pcd.filename LIKE '%_test.py'
            OR pcd.filename LIKE '%Test.py'
        )
    LIMIT 20
    """
    
    df = duckdb.query(query).to_df()
    print(f"Sample test files in AI Agent PRs (Python repos):")
    print(df.to_string(index=False))
    
    # Count test files per agent
    query_count = f"""
    WITH python_repos AS (
        SELECT url FROM '{HF_BASE}/repository.parquet' WHERE language = 'Python'
    )
    SELECT 
        pr.agent,
        COUNT(DISTINCT pcd.filename) as test_files_count,
        COUNT(DISTINCT pcd.pr_id) as prs_with_test_files
    FROM '{HF_BASE}/pr_commit_details.parquet' as pcd
    INNER JOIN '{HF_BASE}/pull_request.parquet' as pr ON pcd.pr_id = pr.id
    INNER JOIN python_repos as repo ON pr.repo_url = repo.url
    WHERE pr.agent IS NOT NULL
        AND pcd.filename LIKE '%.py'
        AND (
            pcd.filename LIKE '%test%' 
            OR pcd.filename LIKE '%_test.py'
            OR pcd.filename LIKE '%Test.py'
            OR pcd.filename LIKE '%/tests/%'
        )
    GROUP BY pr.agent
    ORDER BY prs_with_test_files DESC
    """
    
    df_count = duckdb.query(query_count).to_df()
    print(f"\n\nTest files modified per agent (Python repos):")
    print(df_count.to_string(index=False))
    
    df_count.to_csv(OUTPUT_DIR / "05_test_files_by_agent.csv", index=False)
    print(f"\n✓ Saved: 05_test_files_by_agent.csv")
    
    return df_count


def explore_authorship_classification():
    """
    Classify PRs into AI-Only vs Coauthor based on commit authors.
    """
    section("6. AUTHORSHIP CLASSIFICATION (AI-Only vs Coauthor)")
    
    # For each PR, check if ALL commits are from known AI/bot authors
    query = f"""
    WITH python_repos AS (
        SELECT url FROM '{HF_BASE}/repository.parquet' WHERE language = 'Python'
    ),
    pr_author_analysis AS (
        SELECT 
            pr.id as pr_id,
            pr.number as pr_number,
            pr.agent,
            pr.repo_url,
            pc.author,
            CASE 
                WHEN LOWER(pc.author) LIKE '%[bot]%' THEN 'bot'
                WHEN LOWER(pc.author) LIKE '%copilot%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%devin%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%cursor%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%codex%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%openai%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%anthropic%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%claude%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%swe-agent%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%openhands%' THEN 'ai_agent'
                WHEN LOWER(pc.author) LIKE '%aider%' THEN 'ai_agent'
                ELSE 'human'
            END as author_category
        FROM '{HF_BASE}/pull_request.parquet' as pr
        INNER JOIN python_repos as repo ON pr.repo_url = repo.url
        INNER JOIN '{HF_BASE}/pr_commits.parquet' as pc ON pr.id = pc.pr_id
        WHERE pr.agent IS NOT NULL
    ),
    pr_classification AS (
        SELECT 
            pr_id,
            pr_number,
            agent,
            repo_url,
            COUNT(DISTINCT author) as total_authors,
            COUNT(DISTINCT CASE WHEN author_category = 'human' THEN author END) as human_authors,
            COUNT(DISTINCT CASE WHEN author_category IN ('bot', 'ai_agent') THEN author END) as ai_authors,
            CASE 
                WHEN COUNT(DISTINCT CASE WHEN author_category = 'human' THEN author END) = 0 THEN 'ai_only'
                ELSE 'coauthor'
            END as authorship_type
        FROM pr_author_analysis
        GROUP BY pr_id, pr_number, agent, repo_url
    )
    SELECT 
        agent,
        authorship_type,
        COUNT(*) as pr_count
    FROM pr_classification
    GROUP BY agent, authorship_type
    ORDER BY agent, authorship_type
    """
    
    df = duckdb.query(query).to_df()
    print(f"Authorship classification by agent:")
    
    # Pivot for better readability
    pivot = df.pivot(index='agent', columns='authorship_type', values='pr_count').fillna(0).astype(int)
    pivot['total'] = pivot.sum(axis=1)
    pivot = pivot.sort_values('total', ascending=False)
    print(pivot.to_string())
    
    pivot.to_csv(OUTPUT_DIR / "06_authorship_classification.csv")
    print(f"\n✓ Saved: 06_authorship_classification.csv")
    
    # Summary
    print(f"\n--- SUMMARY ---")
    if 'ai_only' in pivot.columns:
        print(f"Total AI-Only PRs: {pivot['ai_only'].sum()}")
    if 'coauthor' in pivot.columns:
        print(f"Total Coauthor PRs: {pivot['coauthor'].sum()}")
    print(f"Total: {pivot['total'].sum()}")
    
    return pivot


def main():
    """Run all exploratory analyses."""
    print("="*80)
    print(" AIDev Dataset Exploratory Analysis")
    print(" Focus: AI Agent PRs in Python Repositories")
    print("="*80)
    
    # Run analyses
    agents_df = explore_agents()
    python_df = explore_python_repos()
    commits_df = explore_pr_commits_structure()
    coauth_msg, coauth_body = explore_coauthorship_indicators()
    test_files_df = explore_pr_commit_details()
    authorship_df = explore_authorship_classification()
    
    section("FINAL SUMMARY")
    print(f"✓ All analyses complete!")
    print(f"✓ Output files saved to: {OUTPUT_DIR}")
    print(f"\nFiles generated:")
    for f in sorted(OUTPUT_DIR.glob("*.csv")):
        print(f"  - {f.name}")


if __name__ == "__main__":
    main()
