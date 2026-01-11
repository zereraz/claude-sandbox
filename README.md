# Claude Sandbox Guard

Working sandbox isolation for Claude Code using hooks.

## The Problem

Claude Code has a `sandbox` mode that's supposed to restrict file access, but **it has critical flaws** that make it unusable for actual security:

### Flaw 1: Deny Permissions Don't Block File Operations

**What should happen:** In `.claude/settings.json`, you should be able to specify:

```json
{
  "permissions": {
    "deny": [
      "Write(/home/**)",
      "Edit(/etc/**)"
    ]
  }
}
```

**What actually happens:** These deny rules are **completely ignored** for Edit/Write/NotebookEdit tools. The tool will happily write files to denied paths without any error or warning.

**Evidence:** This is confirmed in [GitHub Issue #6631](https://github.com/anthropics/claude-code/issues/6631) - deny permissions work for some tools but not the file editing tools that matter most.

**Why this matters:** This means you cannot use the built-in permission system to prevent Claude from modifying files outside your project directory. A buggy prompt or misunderstood instruction could lead to files being modified anywhere on your system.

### Flaw 2: Wrong Hook Output Format in Documentation

**What the docs say:** Early hook documentation showed:

```json
{"action": "block"}
```

**What actually works:** The correct format is:

```json
{
  "permissionDecision": "deny",
  "permissionDecisionReason": "Reason here"
}
```

If you use the wrong format, Claude ignores the hook output and allows the operation anyway.

**Why this matters:** This makes implementing hooks error-prone. Without the correct format, your security hook appears to run but silently fails to block anything.

### Flaw 3: macOS Sandbox Restrictions Run at OS Level

When you enable `"sandbox.enabled": true`, Claude uses macOS's native sandboxing (sandboxd). This runs at the kernel level and has its own allowlist that's separate from both:

1. The `permissions.deny` rules (which don't work anyway)
2. Your PreToolUse hooks (which run at application level)

**Why this matters:** Even if your hook allows an operation, the macOS sandbox may block it at the OS level. This is why `git init` fails with "Operation not permitted" - git tries to write to `.git/` which the macOS sandbox hasn't explicitly allowed.

**Workaround:** The script sets `"autoAllowBashIfSandboxed": true` to reduce conflicts, but some operations (like git init in fresh repos) may still fail.

### Why Hooks Work When Deny Permissions Don't

Hooks run **after** the permission check but **before** the tool executes. This means:

1. Claude checks `permissions.allow` - passes because we allow `Edit(./**)`
2. Claude calls our PreToolUse hook with the tool invocation details
3. Our hook inspects the actual parameters (file path, command, etc.)
4. Our hook returns `permissionDecision: "deny"` with a reason
5. Claude **actually respects this** and blocks the operation

The key insight: hooks receive the full tool invocation (including parameters), while permissions only see the tool name and pattern. This lets hooks make context-aware decisions.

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
