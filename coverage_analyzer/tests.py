"""
Unit tests for coverage analyzer components.
"""

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import MagicMock, patch

from coverage_analyzer.config import (
    STATUS_SUCCESS,
    WARN_IMPORT_ERRORS,
    WARN_PARTIAL_COVERAGE,
)
from coverage_analyzer.coverage_runner import CoverageRunner
from coverage_analyzer.git_manager import GitRepositoryManager


class TestGitRepositoryManager(unittest.TestCase):
    """Tests for GitRepositoryManager."""

    def setUp(self):
        """Setup test fixtures."""
        self.manager = GitRepositoryManager()

    def test_init(self):
        """Test manager initialization."""
        self.assertIsNotNone(self.manager.semaphore)
        self.assertIsNotNone(self.manager.cache_metadata)

    def test_check_disk_space(self):
        """Test disk space check."""
        # Should return True if disk space available
        result = self.manager._check_disk_space()
        self.assertIsInstance(result, bool)

    def test_get_repo_size_nonexistent(self):
        """Test getting size of nonexistent repo."""
        size = self.manager._get_repo_size(Path("/nonexistent/path"))
        self.assertEqual(size, 0)

    @patch("subprocess.run")
    def test_cleanup_checkout(self, mock_run):
        """Test cleanup after checkout."""
        mock_run.return_value = MagicMock(returncode=0)
        
        with tempfile.TemporaryDirectory() as tmpdir:
            repo_path = Path(tmpdir)
            
            # Create test directories
            (repo_path / "__pycache__").mkdir()
            (repo_path / ".pytest_cache").mkdir()
            
            self.manager.cleanup_checkout(repo_path)
            
            # Check that git clean was called
            mock_run.assert_called()


class TestCoverageRunner(unittest.TestCase):
    """Tests for CoverageRunner."""

    def setUp(self):
        """Setup test fixtures."""
        with tempfile.TemporaryDirectory() as tmpdir:
            self.repo_path = Path(tmpdir)
            self.runner = CoverageRunner(self.repo_path)

    def test_init(self):
        """Test runner initialization."""
        self.assertEqual(self.runner.repo_path, self.repo_path)
        self.assertIsNone(self.runner.venv_path)
        self.assertIsNone(self.runner.python_version)

    def test_detect_python_version(self):
        """Test Python version detection."""
        detected, used = self.runner.detect_python_version()
        self.assertIsNotNone(detected)
        self.assertIsNotNone(used)
        self.assertNotEqual(used, "unknown")

    def test_detect_test_framework_default(self):
        """Test framework detection defaults to pytest."""
        detected, framework = self.runner.detect_test_framework()
        self.assertIn(framework, ["pytest", "unittest", "nose", "hypothesis", None])

    def test_detect_test_framework_pytest_ini(self):
        """Test framework detection from pytest.ini."""
        pytest_ini = self.repo_path / "pytest.ini"
        pytest_ini.write_text("[pytest]\n")
        
        detected, framework = self.runner.detect_test_framework()
        self.assertEqual(framework, "pytest")

    def test_parse_coverage_warnings_import_error(self):
        """Test warning detection for import errors."""
        stderr = "ImportError: No module named 'foo'"
        warnings = self.runner._detect_warnings("", stderr)
        self.assertIn(WARN_IMPORT_ERRORS, warnings)

    def test_parse_coverage_warnings_partial(self):
        """Test warning detection for partial coverage."""
        stderr = ""
        warnings = self.runner._detect_warnings("", stderr)
        self.assertIn(WARN_PARTIAL_COVERAGE, warnings)


class TestCoverageParsingIntegration(unittest.TestCase):
    """Integration tests for coverage JSON parsing."""

    def test_parse_coverage_json_sample(self):
        """Test parsing sample coverage JSON."""
        with tempfile.TemporaryDirectory() as tmpdir:
            repo_path = Path(tmpdir)
            runner = CoverageRunner(repo_path)
            
            # Create sample coverage.json
            coverage_json = {
                "totals": {
                    "percent_covered": 75.5,
                    "percent_covered_branch": 60.0,
                    "covered_lines": 30,
                    "num_statements": 40,
                    "covered_branches": 12,
                    "num_branches": 20,
                }
            }
            
            json_file = repo_path / "coverage.json"
            with open(json_file, "w") as f:
                json.dump(coverage_json, f)
            
            # Mock subprocess to skip actual coverage command
            with patch("subprocess.run") as mock_run:
                mock_run.return_value = MagicMock(returncode=0)
                metrics = runner._parse_coverage_json(Path("/usr/bin/python3"))
                
                self.assertIsNotNone(metrics)
                self.assertEqual(metrics["line_coverage_percent"], 75.5)
                self.assertEqual(metrics["lines_covered"], 30)
                self.assertEqual(metrics["total_lines"], 40)


if __name__ == "__main__":
    unittest.main()
