"""
Tests for the sandbox guard hook.

Run with: uv run pytest tests/
"""
import json
import os
import sys
from pathlib import Path

import pytest

# Add the hooks directory to path so we can import the hook
HOOKS_DIR = Path(__file__).parent.parent / ".claude" / "hooks"
sys.path.insert(0, str(HOOKS_DIR))

# Import after adding to path
import sandbox_guard


class TestSandboxGuard:
    """Test the sandbox guard hook functionality."""

    def setup_method(self):
        """Set up test fixtures."""
        # Set a fake project root for testing
        self.test_project_root = Path("/tmp/test-project")
        os.environ["HOOK_PROJECT_ROOT"] = str(self.test_project_root)
        # Reload module to pick up new env var
        sys.modules.pop("sandbox_guard", None)
        import importlib
        sandbox_guard = importlib.reload(sandbox_guard)
        self.sandbox_guard = sandbox_guard

    def test_is_subpath_within_directory(self):
        """Test that subpath detection works for files within directory."""
        parent = Path("/home/user/project")
        child = Path("/home/user/project/src/file.py")
        assert self.sandbox_guard.is_subpath(child, parent) is True

    def test_is_subpath_outside_directory(self):
        """Test that subpath detection rejects files outside directory."""
        parent = Path("/home/user/project")
        other = Path("/home/user/other-project/file.py")
        assert self.sandbox_guard.is_subpath(other, parent) is False

    def test_is_subpath_sibling_directory(self):
        """Test that subpath detection rejects sibling directories."""
        parent = Path("/home/user/project")
        sibling = Path("/home/user/project-sibling/file.py")
        assert self.sandbox_guard.is_subpath(sibling, parent) is False

    def test_is_allowed_edit_within_project(self):
        """Test that editing files within project is allowed."""
        assert self.sandbox_guard.is_allowed_edit("/tmp/test-project/file.py") is True
        assert self.sandbox_guard.is_allowed_edit("/tmp/test-project/src/deeply/nested/file.py") is True

    def test_is_allowed_edit_outside_project(self):
        """Test that editing files outside project is denied."""
        assert self.sandbox_guard.is_allowed_edit("/tmp/other-project/file.py") is False
        assert self.sandbox_guard.is_allowed_edit("/home/user/secrets.txt") is False

    def test_extract_paths_from_command_quoted(self):
        """Test extracting quoted paths from bash commands."""
        cmd = 'cat "/path/to/file.txt"'
        paths = self.sandbox_guard.extract_paths_from_command(cmd)
        assert "/path/to/file.txt" in paths

        cmd = "grep 'pattern' /path/to/file.txt"
        paths = self.sandbox_guard.extract_paths_from_command(cmd)
        assert "/path/to/file.txt" in paths

    def test_extract_paths_from_command_unquoted(self):
        """Test extracting unquoted paths from bash commands."""
        cmd = "ls /home/user/project"
        paths = self.sandbox_guard.extract_paths_from_command(cmd)
        assert "/home/user/project" in paths

    def test_extract_paths_from_command_pipes(self):
        """Test extracting paths from piped commands."""
        cmd = "cat /tmp/file.txt | grep test"
        paths = self.sandbox_guard.extract_paths_from_command(cmd)
        assert "/tmp/file.txt" in paths

    def test_is_allowed_bash_project_path(self):
        """Test that bash with project paths is allowed."""
        allowed, reason = self.sandbox_guard.is_allowed_bash("ls /tmp/test-project")
        assert allowed is True
        assert reason == ""

    def test_is_allowed_bash_tmp_path(self):
        """Test that bash with /tmp paths is allowed."""
        allowed, reason = self.sandbox_guard.is_allowed_bash("cat /tmp/file.txt")
        assert allowed is True
        assert reason == ""

    def test_is_allowed_bash_dev_path(self):
        """Test that bash with /dev paths is allowed."""
        allowed, reason = self.sandbox_guard.is_allowed_bash("echo test > /dev/null")
        assert allowed is True
        assert reason == ""

    def test_is_allowed_bash_disallowed_path(self):
        """Test that bash with outside paths is denied."""
        allowed, reason = self.sandbox_guard.is_allowed_bash("cat /home/user/secrets.txt")
        assert allowed is False
        assert "outside project not allowed" in reason

    def test_is_allowed_bash_claud_projects_path(self):
        """Test that bash accessing ~/.claude/projects is allowed."""
        allowed, reason = self.sandbox_guard.is_allowed_bash("ls ~/.claude/projects")
        assert allowed is True
        assert reason == ""

    def test_hook_format_allow(self):
        """Test that hook returns correct format for allowed operations."""
        input_data = {
            "tool": "Read",
            "parameters": {"file_path": "/tmp/test-project/file.txt"}
        }
        # Simulate stdin
        import io
        old_stdin = sys.stdin
        sys.stdin = io.StringIO(json.dumps(input_data))

        try:
            # Capture stdout
            import contextlib
            f = io.StringIO()
            with contextlib.redirect_stdout(f):
                self.sandbox_guard.main()
            result = json.loads(f.getvalue())
            assert result["permissionDecision"] == "allow"
        finally:
            sys.stdin = old_stdin

    def test_hook_format_deny_write(self):
        """Test that hook denies write operations outside project."""
        input_data = {
            "tool": "Write",
            "parameters": {"file_path": "/tmp/other-project/file.txt"}
        }
        import io
        old_stdin = sys.stdin
        sys.stdin = io.StringIO(json.dumps(input_data))

        try:
            import contextlib
            f = io.StringIO()
            with contextlib.redirect_stdout(f):
                self.sandbox_guard.main()
            result = json.loads(f.getvalue())
            assert result["permissionDecision"] == "deny"
            assert "outside project not allowed" in result["permissionDecisionReason"]
        finally:
            sys.stdin = old_stdin

    def test_hook_format_deny_bash(self):
        """Test that hook denies bash operations outside project."""
        input_data = {
            "tool": "Bash",
            "parameters": {"command": "cat /etc/passwd"}
        }
        import io
        old_stdin = sys.stdin
        sys.stdin = io.StringIO(json.dumps(input_data))

        try:
            import contextlib
            f = io.StringIO()
            with contextlib.redirect_stdout(f):
                self.sandbox_guard.main()
            result = json.loads(f.getvalue())
            assert result["permissionDecision"] == "deny"
            assert "outside project not allowed" in result["permissionDecisionReason"]
        finally:
            sys.stdin = old_stdin


class TestEdgeCases:
    """Test edge cases and boundary conditions."""

    def test_symlinks_within_project(self):
        """Test handling of symlinks within project."""
        # Note: This test documents current behavior
        # Symlinks that resolve outside project would be denied
        os.environ["HOOK_PROJECT_ROOT"] = "/tmp/test-project"
        sys.modules.pop("sandbox_guard", None)
        import importlib
        sandbox_guard = importlib.reload(sandbox_guard)

        # Symlink within project - allowed
        assert sandbox_guard.is_allowed_edit("/tmp/test-project/link") is True

    def test_relative_paths(self):
        """Test handling of relative paths."""
        os.environ["HOOK_PROJECT_ROOT"] = "/tmp/test-project"
        sys.modules.pop("sandbox_guard", None)
        import importlib
        sandbox_guard = importlib.reload(sandbox_guard)

        # Relative path expands to absolute - this would be denied
        # because ../ goes outside project
        # The hook uses resolve() which expands relative paths
        allowed, reason = sandbox_guard.is_allowed_bash("cat ../other-file.txt")
        # This depends on how resolve() handles the path
        # The test documents current behavior

    def test_empty_command(self):
        """Test handling of empty bash command."""
        os.environ["HOOK_PROJECT_ROOT"] = "/tmp/test-project"
        sys.modules.pop("sandbox_guard", None)
        import importlib
        sandbox_guard = importlib.reload(sandbox_guard)

        allowed, reason = sandbox_guard.is_allowed_bash("")
        assert allowed is True  # Empty command has no paths

    def test_command_with_no_paths(self):
        """Test bash command that doesn't reference any paths."""
        os.environ["HOOK_PROJECT_ROOT"] = "/tmp/test-project"
        sys.modules.pop("sandbox_guard", None)
        import importlib
        sandbox_guard = importlib.reload(sandbox_guard)

        allowed, reason = sandbox_guard.is_allowed_bash("echo hello world")
        assert allowed is True

    def test_malformed_json_input(self):
        """Test that malformed JSON input is handled gracefully."""
        import io
        old_stdin = sys.stdin
        sys.stdin = io.StringIO("not valid json")

        try:
            import contextlib
            import importlib
            sandbox_guard = importlib.reload(sandbox_guard)

            f = io.StringIO()
            with contextlib.redirect_stdout(f):
                sandbox_guard.main()
            result = json.loads(f.getvalue())
            # Should allow when input is malformed (fail open)
            assert result["permissionDecision"] == "allow"
        finally:
            sys.stdin = old_stdin
