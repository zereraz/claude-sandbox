# Claude Sandbox Guard

Working sandbox isolation for Claude Code using hooks.

## The Problem

Claude Code has a `sandbox` mode that's supposed to restrict file access, but **it doesn't work properly**:

1. **Deny permissions are broken** - The `permissions.deny` setting in `.claude/settings.json` does NOT block Edit/Write tools. This is a confirmed bug ([GitHub #6631](https://github.com/anthropics/claude-code/issues/6631)).

2. **Hooks actually work** - The `hooks.PreToolUse` system CAN block operations, but requires correct JSON output format.

3. **Git integration issues** - When sandbox is enabled, git operations may fail with "Operation not permitted" because the macOS sandbox runs at OS level with its own restrictions.

## The Solution

Use **PreToolUse hooks** instead of deny permissions. Hooks run before each tool execution and can return:

```json
{
  "permissionDecision": "deny",
  "permissionDecisionReason": "Edit/Write outside project not allowed"
}
```

### What This Repo Provides

- `bin/claude-sandbox-init` - One-command sandbox setup for any project
- Hook script that restricts Edit/Write/Bash to project directory only
- Allows bash access to: project dir, `~/.claude/projects` (for history), `/tmp`, and `/dev`

## Installation

```bash
# Clone this repo
cd ~/Code/Zereraz/claude-sandbox

# Add to PATH (add to your ~/.zshrc or ~/.bashrc)
export PATH="$PATH:$HOME/Code/Zereraz/claude-sandbox/bin"
```

## Usage

```bash
# Initialize sandbox for a new project
claude-sandbox-init /path/to/project

# Or for current directory
claude-sandbox-init
```

This creates:
- `.claude/hooks/sandbox-guard.py` - The enforcement hook
- `.claude/settings.json` - Settings with hook registered

## What Gets Blocked

| Tool | Blocked When |
|------|-------------|
| Edit | File path is outside project directory |
| Write | File path is outside project directory |
| Bash | Command contains paths outside allowed directories |

## What Gets Allowed

- **Edit/Write**: Any file within the project directory
- **Bash**: Commands that only access:
  - Project directory
  - `~/.claude/projects` (for Claude's session history)
  - `/tmp` (temporary files)
  - `/dev` (stdout, stderr, etc.)

## Testing

Run the test suite:

```bash
# Install uv if you haven't
pip install uv

# Run tests
uv run pytest tests/
```

## How It Works

### Hook Input Format (from Claude)

```json
{
  "tool": "Edit",
  "parameters": {
    "file_path": "/some/path",
    "old_string": "...",
    "new_string": "..."
  }
}
```

### Hook Output Format (to Claude)

```json
{
  "permissionDecision": "allow"  // or "deny"
}
```

If denying:
```json
{
  "permissionDecision": "deny",
  "permissionDecisionReason": "Reason for denial"
}
```

## Known Issues

1. **Git init may fail** - When first enabling sandbox on a project, `git init` might fail with "Operation not permitted". This is because the macOS sandbox has its own restrictions that run at a lower level than the hook. Workaround: Run `git init` before enabling sandbox, or disable sandbox temporarily.

2. **Path extraction from bash commands is heuristic** - The regex-based path extraction may miss some edge cases. Always test bash commands after enabling sandbox.

## References

- [GitHub Issue #6631 - Deny permissions don't work](https://github.com/anthropics/claude-code/issues/6631)
- [GitHub Issue #4669 - Hook format documentation](https://github.com/anthropics/claude-code/issues/4669)
