# Usage Examples

## Basic Setup

```bash
# Navigate to your project
cd ~/projects/my-project

# Initialize sandbox
claude-sandbox-init

# Check what was created
ls -la .claude/
# .claude/
#   hooks/
#     sandbox-guard.py
#   settings.json
```

## What Gets Blocked

### Editing Files Outside Project

```bash
# This will be BLOCKED - file is outside project
echo "test" > /tmp/other-project/file.txt

# Claude will respond with error:
# "Edit/Write outside project not allowed: /tmp/other-project/file.txt"
```

### Bash Commands with Outside Paths

```bash
# This will be BLOCKED - accessing /etc/passwd
cat /etc/passwd

# This will be BLOCKED - accessing ~/Documents
ls ~/Documents
```

## What Gets Allowed

### Editing Files Within Project

```bash
# This works - file is in project
echo "test" > ./myfile.txt

# This works - nested path in project
mkdir -p src/utils && touch src/utils/helper.py
```

### Bash Commands Within Allowed Paths

```bash
# Project directory - allowed
ls -la
cat ./config.json

# /tmp - allowed
cat /tmp/my-temp-file.txt

# /dev - allowed (for redirection)
echo "test" > /dev/null

# ~/.claude/projects - allowed (for Claude's history)
ls ~/.claude/projects
```

## Common Patterns

### Installing Dependencies Within Project

```bash
# This works - everything stays in project
npm install  # packages go to ./node_modules
pip install -r requirements.txt  # venv in project
```

### Building Projects

```bash
# This works - build outputs to project
npm run build  # outputs to ./dist
cargo build  # outputs to ./target
```

### Temporary Files

```bash
# This works - /tmp is allowed
mktemp /tmp/my-temp-XXXXXX
```

## Testing the Sandbox

After running `claude-sandbox-init`, try these commands to verify:

```bash
# Should work - within project
echo "hello" > test.txt

# Should work - /tmp is allowed
echo "temp" > /tmp/test.txt

# Should FAIL - outside project
echo "fail" > /tmp/other-project/test.txt
```

## Disabling the Sandbox

To temporarily disable the sandbox guard:

```bash
# Remove the hook from settings.json
# Edit .claude/settings.json and remove the "hooks" section

# Or disable sandbox entirely
# Edit .claude/settings.json and set "sandbox.enabled" to false
```

## Re-enabling After Changes

```bash
# Just run the init script again
claude-sandbox-init
```

## Troubleshooting

### "Operation not permitted" with git

If `git init` fails after enabling sandbox:

1. Initialize git BEFORE running `claude-sandbox-init`
2. Or disable sandbox temporarily, run git init, then re-enable
3. Or use `git init` from outside Claude Code (in your terminal)

### Commands seem to hang

This usually means the hook is waiting for input. Check:
- The hook script is executable: `chmod +x .claude/hooks/sandbox-guard.py`
- Python 3 is available: `which python3`

### Files still being written outside project

Check that the hook is registered in `.claude/settings.json`:
```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Edit|Write|Bash",
        "hooks": [...]
      }
    ]
  }
}
```
