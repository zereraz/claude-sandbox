# Claude Sandbox Guard

Lightweight, working sandbox isolation for Claude Code using hooks. Version 0.2.0.

## The Problem

Claude Code's built-in permission system has **critical flaws**:

1. **Deny permissions don't work** for Edit/Write/NotebookEdit tools ([Issue #6631](https://github.com/anthropics/claude-code/issues/6631))
2. **Built-in sandbox** may conflict with legitimate project operations
3. **Permission decisions** can be bypassed with `--dangerously-skip-permissions`

## The Solution

Use **PreToolUse hooks with exit code 2** for hard blocks that work even in dangerous mode.

### How Claude's Permission System Works

```
┌─────────────────────────────────────────────────────────┐
│                    User Request                         │
└─────────────────────────────────────────────────────────┘
                           │
                           ▼
┌─────────────────────────────────────────────────────────┐
│ Layer 1: permissions.allow                              │
│ "Should I prompt the user?"                             │
│ - Match → no prompt, continue                           │
│ - No match → prompt user (unless --dangerously-skip)    │
└─────────────────────────────────────────────────────────┘
                           │
                           ▼
┌─────────────────────────────────────────────────────────┐
│ Layer 2: PreToolUse Hook                                │
│ "Should I block this?"                                  │
│ - exit(0) → allow                                       │
│ - exit(2) + stderr → HARD BLOCK (always enforced)       │
└─────────────────────────────────────────────────────────┘
                           │
                           ▼
                    Tool Executes
```

**Key insight:** Exit code 2 is a command failure, not a permission decision - it works even with `--dangerously-skip-permissions`.

### What This Repo Provides

- `bin/claude-sandbox-init` - One-command sandbox setup for any project
- Hook script that restricts Edit/Write/Bash to project directory only
- Allows bash access to: project dir, `~/.claude/projects` (for history), `/tmp`, and `/dev`
- **No built-in sandbox dependency** - hook is the single source of truth

## Installation

**Quick install (recommended):**
```bash
curl -fsSL https://raw.githubusercontent.com/Zereraz/claude-sandbox/main/install.sh | bash
```

**Install specific version:**
```bash
# Latest stable release
curl -fsSL .../install.sh | bash -s -- stable

# Latest development (main branch)
curl -fsSL .../install.sh | bash -s -- latest

# Specific version
curl -fsSL .../install.sh | bash -s -- 0.2.0
```

**Custom install location:**
```bash
CLAUDE_SANDBOX_DIR=/opt/claude-sandbox \
curl -fsSL .../install.sh | bash
```

**Manual install:**
```bash
git clone https://github.com/Zereraz/claude-sandbox.git ~/.claude-sandbox
export PATH="$PATH:$HOME/.claude-sandbox/bin"  # add to ~/.zshrc or ~/.bashrc
```

**Requirements:**
- Claude Code >= 2.0.0 (run `claude --version` to check)
- Python 3.10+
- Bash
- git, curl or wget

## Usage

```bash
# Initialize sandbox for a new project
claude-sandbox init /path/to/project

# Or for current directory
claude-sandbox init

# Analyze settings and check for conflicts
claude-sandbox check

# Quick health check
claude-sandbox status
```

### Commands

| Command | Description |
|---------|-------------|
| `init [path]` | Initialize sandbox in project |
| `check [path]` | Analyze settings, show conflicts and guarantees |
| `status [path]` | Quick health check (ACTIVE/BROKEN/etc) |
| `remove [path]` | Remove sandbox from project |

### What Gets Created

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
  "tool_name": "Edit",
  "tool_input": {
    "file_path": "/some/path",
    "old_string": "...",
    "new_string": "..."
  }
}
```

### Hook Output Format (to Claude)

**Allow:** Exit with code 0 (no output needed)

**Block:** Exit with code 2 and print reason to stderr

```python
print("BLOCKED: Edit/Write outside project not allowed", file=sys.stderr)
sys.exit(2)
```

This is a **hard block** that works even with `--dangerously-skip-permissions`.

## Settings Hierarchy

Claude Code loads settings from multiple files (highest priority first):

1. `.claude/settings.local.json` - Local overrides (not committed)
2. `.claude/settings.json` - Project settings
3. `~/.claude/settings.json` - Global user settings

**Potential conflicts:**
- Global hooks may interfere with project hooks
- Local settings can override/disable project sandbox
- Run `claude-sandbox check` to detect conflicts

## Known Issues

1. **Path extraction from bash commands is heuristic** - The regex-based path extraction may miss some edge cases (e.g., paths constructed dynamically). Always test bash commands after enabling sandbox.

2. **Read operations are not restricted** - The hook only blocks Edit/Write/Bash. Claude can still read any file on the system. This is intentional to allow context gathering.

## References

- [GitHub Issue #6631 - Deny permissions don't work](https://github.com/anthropics/claude-code/issues/6631)
- [GitHub Issue #4669 - Hook format documentation](https://github.com/anthropics/claude-code/issues/4669)
