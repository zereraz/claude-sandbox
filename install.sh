#!/bin/bash
# claude-sandbox installer
# Usage: curl -fsSL https://raw.githubusercontent.com/<user>/claude-sandbox/main/install.sh | bash

set -e

REPO_URL="${CLAUDE_SANDBOX_REPO:-https://github.com/Zereraz/claude-sandbox.git}"
INSTALL_DIR="${CLAUDE_SANDBOX_DIR:-$HOME/.claude-sandbox}"

echo "Installing claude-sandbox..."

# Clone or update
if [[ -d "$INSTALL_DIR" ]]; then
    echo "Updating existing installation..."
    cd "$INSTALL_DIR"
    git pull --ff-only
else
    echo "Cloning to $INSTALL_DIR..."
    git clone --depth 1 "$REPO_URL" "$INSTALL_DIR"
fi

# Make executable
chmod +x "$INSTALL_DIR/bin/claude-sandbox"
chmod +x "$INSTALL_DIR/bin/claude-sandbox-init"

# Detect shell config
if [[ -f "$HOME/.zshrc" ]]; then
    SHELL_RC="$HOME/.zshrc"
elif [[ -f "$HOME/.bashrc" ]]; then
    SHELL_RC="$HOME/.bashrc"
else
    SHELL_RC=""
fi

# Add to PATH if not already there
PATH_LINE="export PATH=\"\$PATH:$INSTALL_DIR/bin\""

if [[ -n "$SHELL_RC" ]]; then
    if ! grep -q "claude-sandbox" "$SHELL_RC" 2>/dev/null; then
        echo "" >> "$SHELL_RC"
        echo "# claude-sandbox" >> "$SHELL_RC"
        echo "$PATH_LINE" >> "$SHELL_RC"
        echo "Added to $SHELL_RC"
    else
        echo "PATH already configured in $SHELL_RC"
    fi
else
    echo "Add this to your shell config:"
    echo "  $PATH_LINE"
fi

# Version check
INSTALLED_VERSION=$("$INSTALL_DIR/bin/claude-sandbox" version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || echo "unknown")

echo ""
echo "✓ claude-sandbox $INSTALLED_VERSION installed"
echo ""
echo "Usage:"
echo "  claude-sandbox init     # Initialize in current project"
echo "  claude-sandbox check    # Analyze settings"
echo "  claude-sandbox status   # Quick health check"
echo ""
echo "Restart your shell or run: source $SHELL_RC"
