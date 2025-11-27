#!/usr/bin/env python3
"""
Cache cleanup utility for Coverage Analyzer.

This script manages the cache directory used for cloned repositories
and working copies. It can:
- Show cache statistics
- Clean old working copies
- Clean all cache
- Clean specific repositories
"""

import argparse
import logging
import shutil
import sys
from datetime import datetime, timedelta
from pathlib import Path
from typing import List, Tuple

# Setup logging
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s - %(levelname)s - %(message)s",
)
logger = logging.getLogger(__name__)


def get_cache_dir() -> Path:
    """Get the cache directory path."""
    if Path("/cache").exists():
        return Path("/cache")
    return Path("/tmp/coverage_analyzer_cache")


def get_dir_size(path: Path) -> int:
    """Get total size of directory in bytes."""
    total = 0
    try:
        for entry in path.rglob("*"):
            if entry.is_file():
                total += entry.stat().st_size
    except (OSError, PermissionError):
        pass
    return total


def format_size(size_bytes: int) -> str:
    """Format size in human-readable format."""
    for unit in ["B", "KB", "MB", "GB"]:
        if size_bytes < 1024:
            return f"{size_bytes:.1f} {unit}"
        size_bytes /= 1024
    return f"{size_bytes:.1f} TB"


def get_cache_stats(cache_dir: Path) -> dict:
    """Get statistics about the cache."""
    stats = {
        "total_size": 0,
        "repos": [],
        "working_copies": [],
        "pip_cache_size": 0,
    }
    
    # Repos cache
    repos_dir = cache_dir / "repos"
    if repos_dir.exists():
        for owner_dir in repos_dir.iterdir():
            if owner_dir.is_dir():
                for repo_dir in owner_dir.iterdir():
                    if repo_dir.is_dir():
                        size = get_dir_size(repo_dir)
                        stats["repos"].append({
                            "name": f"{owner_dir.name}/{repo_dir.name}",
                            "path": repo_dir,
                            "size": size,
                        })
                        stats["total_size"] += size
    
    # Working copies
    working_dir = cache_dir / "working"
    if working_dir.exists():
        for owner_dir in working_dir.iterdir():
            if owner_dir.is_dir():
                for copy_dir in owner_dir.iterdir():
                    if copy_dir.is_dir():
                        size = get_dir_size(copy_dir)
                        mtime = datetime.fromtimestamp(copy_dir.stat().st_mtime)
                        stats["working_copies"].append({
                            "name": copy_dir.name,
                            "path": copy_dir,
                            "size": size,
                            "modified": mtime,
                        })
                        stats["total_size"] += size
    
    # Pip cache
    pip_dir = cache_dir / "pip"
    if pip_dir.exists():
        stats["pip_cache_size"] = get_dir_size(pip_dir)
        stats["total_size"] += stats["pip_cache_size"]
    
    return stats


def show_stats(cache_dir: Path) -> None:
    """Show cache statistics."""
    print(f"\n📊 Cache Statistics: {cache_dir}")
    print("=" * 60)
    
    if not cache_dir.exists():
        print("Cache directory does not exist.")
        return
    
    stats = get_cache_stats(cache_dir)
    
    print(f"\n📦 Total Size: {format_size(stats['total_size'])}")
    
    print(f"\n📁 Repositories ({len(stats['repos'])}):")
    for repo in sorted(stats["repos"], key=lambda x: -x["size"])[:10]:
        print(f"  {repo['name']}: {format_size(repo['size'])}")
    if len(stats["repos"]) > 10:
        print(f"  ... and {len(stats['repos']) - 10} more")
    
    print(f"\n🔧 Working Copies ({len(stats['working_copies'])}):")
    for copy in sorted(stats["working_copies"], key=lambda x: x["modified"], reverse=True)[:5]:
        age = datetime.now() - copy["modified"]
        age_str = f"{age.days}d" if age.days > 0 else f"{age.seconds // 3600}h"
        print(f"  {copy['name'][:50]}: {format_size(copy['size'])} ({age_str} ago)")
    if len(stats["working_copies"]) > 5:
        print(f"  ... and {len(stats['working_copies']) - 5} more")
    
    print(f"\n📦 Pip Cache: {format_size(stats['pip_cache_size'])}")


def clean_working_copies(cache_dir: Path, max_age_hours: int = 24, dry_run: bool = False) -> int:
    """
    Clean working copies older than max_age_hours.
    
    Returns:
        Number of directories cleaned.
    """
    working_dir = cache_dir / "working"
    if not working_dir.exists():
        return 0
    
    cutoff = datetime.now() - timedelta(hours=max_age_hours)
    cleaned = 0
    
    for owner_dir in working_dir.iterdir():
        if not owner_dir.is_dir():
            continue
        
        for copy_dir in owner_dir.iterdir():
            if not copy_dir.is_dir():
                continue
            
            mtime = datetime.fromtimestamp(copy_dir.stat().st_mtime)
            if mtime < cutoff:
                size = get_dir_size(copy_dir)
                if dry_run:
                    print(f"Would delete: {copy_dir.name} ({format_size(size)})")
                else:
                    shutil.rmtree(copy_dir, ignore_errors=True)
                    logger.info(f"Deleted: {copy_dir.name} ({format_size(size)})")
                cleaned += 1
    
    return cleaned


def clean_all(cache_dir: Path, dry_run: bool = False) -> None:
    """Clean entire cache directory."""
    if not cache_dir.exists():
        print("Cache directory does not exist.")
        return
    
    size = get_dir_size(cache_dir)
    
    if dry_run:
        print(f"Would delete entire cache: {format_size(size)}")
    else:
        shutil.rmtree(cache_dir, ignore_errors=True)
        logger.info(f"Deleted entire cache: {format_size(size)}")


def main():
    parser = argparse.ArgumentParser(
        description="Cache cleanup utility for Coverage Analyzer",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  python cache_cleanup.py --stats              # Show cache statistics
  python cache_cleanup.py --clean-working      # Clean old working copies
  python cache_cleanup.py --clean-all          # Clean entire cache
  python cache_cleanup.py --clean-working --dry-run  # Preview what would be cleaned
        """,
    )
    
    parser.add_argument(
        "--stats",
        action="store_true",
        help="Show cache statistics",
    )
    parser.add_argument(
        "--clean-working",
        action="store_true",
        help="Clean working copies older than --max-age hours",
    )
    parser.add_argument(
        "--clean-all",
        action="store_true",
        help="Clean entire cache directory",
    )
    parser.add_argument(
        "--max-age",
        type=int,
        default=24,
        help="Maximum age in hours for working copies (default: 24)",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Show what would be cleaned without actually deleting",
    )
    parser.add_argument(
        "--cache-dir",
        type=Path,
        default=None,
        help="Override cache directory path",
    )
    
    args = parser.parse_args()
    
    cache_dir = args.cache_dir or get_cache_dir()
    
    if args.stats or not any([args.clean_working, args.clean_all]):
        show_stats(cache_dir)
    
    if args.clean_working:
        print(f"\n🧹 Cleaning working copies older than {args.max_age} hours...")
        cleaned = clean_working_copies(cache_dir, args.max_age, args.dry_run)
        print(f"Cleaned {cleaned} working copies")
    
    if args.clean_all:
        if not args.dry_run:
            confirm = input("\n⚠️  This will delete ALL cached data. Continue? [y/N]: ")
            if confirm.lower() != "y":
                print("Cancelled.")
                return
        clean_all(cache_dir, args.dry_run)


if __name__ == "__main__":
    main()
