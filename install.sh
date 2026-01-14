#!/bin/bash
# claude-sandbox installer
# Usage: curl -fsSL <url>/install.sh | bash [-s -- [stable|latest|VERSION]]

set -e

# Parse command line arguments
TARGET="${1:-stable}"

# Validate target
if [[ ! "$TARGET" =~ ^(stable|latest|[0-9]+\.[0-9]+\.[0-9]+)$ ]]; then
    echo "Usage: $0 [stable|latest|VERSION]" >&2
    echo "  stable  - Latest stable release (default)" >&2
    echo "  latest  - Latest commit on main branch" >&2
    echo "  X.Y.Z   - Specific version (e.g., 0.2.0)" >&2
    exit 1
fi

# Configuration
REPO_OWNER="${CLAUDE_SANDBOX_OWNER:-Zereraz}"
REPO_NAME="${CLAUDE_SANDBOX_REPO:-claude-sandbox}"
INSTALL_DIR="${CLAUDE_SANDBOX_DIR:-$HOME/.claude-sandbox}"
GITHUB_RAW="https://raw.githubusercontent.com/$REPO_OWNER/$REPO_NAME"
GITHUB_API="https://api.github.com/repos/$REPO_OWNER/$REPO_NAME"
GITHUB_REPO="https://github.com/$REPO_OWNER/$REPO_NAME"

# Colors (disable if not terminal)
if [[ -t 1 ]]; then
    RED='\033[0;31m'
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    NC='\033[0m'
else
    RED='' GREEN='' YELLOW='' NC=''
fi

log_info() { echo -e "${GREEN}→${NC} $1"; }
log_warn() { echo -e "${YELLOW}⚠${NC} $1"; }
log_error() { echo -e "${RED}✗${NC} $1" >&2; }
log_success() { echo -e "${GREEN}✓${NC} $1"; }

# Check for required dependencies
DOWNLOADER=""
if command -v curl >/dev/null 2>&1; then
    DOWNLOADER="curl"
elif command -v wget >/dev/null 2>&1; then
    DOWNLOADER="wget"
else
    log_error "Either curl or wget is required but neither is installed"
    exit 1
fi

# Check for git
if ! command -v git >/dev/null 2>&1; then
    log_error "git is required but not installed"
    exit 1
fi

# Check for python3
if ! command -v python3 >/dev/null 2>&1; then
    log_error "python3 is required but not installed"
    exit 1
fi

# Check python version
PYTHON_VERSION=$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')
if [[ "$(printf '%s\n' "3.10" "$PYTHON_VERSION" | sort -V | head -n1)" != "3.10" ]]; then
    log_error "Python >= 3.10 required, found $PYTHON_VERSION"
    exit 1
fi

# Check if jq is available (optional, for API parsing)
HAS_JQ=false
if command -v jq >/dev/null 2>&1; then
    HAS_JQ=true
fi

# Download function that works with both curl and wget
download() {
    local url="$1"
    local output="$2"

    if [[ "$DOWNLOADER" == "curl" ]]; then
        if [[ -n "$output" ]]; then
            curl -fsSL -o "$output" "$url"
        else
            curl -fsSL "$url"
        fi
    else
        if [[ -n "$output" ]]; then
            wget -q -O "$output" "$url"
        else
            wget -q -O - "$url"
        fi
    fi
}

# Get latest release tag from GitHub API
get_latest_release() {
    local response
    response=$(download "$GITHUB_API/releases/latest" 2>/dev/null) || {
        log_warn "Could not fetch latest release, falling back to main branch"
        echo "main"
        return
    }

    if [[ "$HAS_JQ" == true ]]; then
        echo "$response" | jq -r '.tag_name // "main"'
    else
        # Simple regex extraction for tag_name
        if [[ $response =~ \"tag_name\"[[:space:]]*:[[:space:]]*\"([^\"]+)\" ]]; then
            echo "${BASH_REMATCH[1]}"
        else
            echo "main"
        fi
    fi
}

# Resolve target to git ref
resolve_target() {
    local target="$1"

    case "$target" in
        stable)
            get_latest_release
            ;;
        latest)
            echo "main"
            ;;
        *)
            # Specific version - check if it exists as tag
            if git ls-remote --tags "$GITHUB_REPO" "refs/tags/v$target" | grep -q .; then
                echo "v$target"
            elif git ls-remote --tags "$GITHUB_REPO" "refs/tags/$target" | grep -q .; then
                echo "$target"
            else
                log_error "Version $target not found"
                exit 1
            fi
            ;;
    esac
}

# Verify checksum of a file
verify_checksum() {
    local file="$1"
    local expected="$2"
    local actual

    if [[ "$(uname -s)" == "Darwin" ]]; then
        actual=$(shasum -a 256 "$file" | cut -d' ' -f1)
    else
        actual=$(sha256sum "$file" | cut -d' ' -f1)
    fi

    if [[ "$actual" != "$expected" ]]; then
        log_error "Checksum verification failed"
        log_error "  Expected: $expected"
        log_error "  Actual:   $actual"
        return 1
    fi
    return 0
}

# Main installation
main() {
    echo ""
    echo "claude-sandbox installer"
    echo "========================"
    echo ""

    log_info "Target: $TARGET"

    # Resolve target to git ref
    local git_ref
    git_ref=$(resolve_target "$TARGET")
    log_info "Resolved to: $git_ref"

    # Check if already installed
    if [[ -d "$INSTALL_DIR/.git" ]]; then
        log_info "Updating existing installation at $INSTALL_DIR"
        cd "$INSTALL_DIR"

        # Fetch and checkout
        git fetch --all --tags --quiet
        git checkout "$git_ref" --quiet 2>/dev/null || git checkout "origin/$git_ref" --quiet

        if [[ "$git_ref" == "main" ]]; then
            git pull --ff-only --quiet 2>/dev/null || true
        fi
    else
        log_info "Installing to $INSTALL_DIR"

        # Clone repository
        if [[ "$git_ref" == "main" ]]; then
            git clone --depth 1 "$GITHUB_REPO.git" "$INSTALL_DIR" --quiet
        else
            git clone --depth 1 --branch "$git_ref" "$GITHUB_REPO.git" "$INSTALL_DIR" --quiet
        fi
        cd "$INSTALL_DIR"
    fi

    # Get installed version
    local installed_version
    installed_version=$(grep -oE 'VERSION="[^"]+"' bin/claude-sandbox 2>/dev/null | cut -d'"' -f2 || echo "unknown")

    # Make scripts executable
    chmod +x bin/claude-sandbox bin/claude-sandbox-init

    # Detect shell config
    local shell_rc=""
    if [[ -f "$HOME/.zshrc" ]]; then
        shell_rc="$HOME/.zshrc"
    elif [[ -f "$HOME/.bashrc" ]]; then
        shell_rc="$HOME/.bashrc"
    elif [[ -f "$HOME/.profile" ]]; then
        shell_rc="$HOME/.profile"
    fi

    # Add to PATH if not already there
    local path_line="export PATH=\"\$PATH:$INSTALL_DIR/bin\""

    if [[ -n "$shell_rc" ]]; then
        if ! grep -q "claude-sandbox" "$shell_rc" 2>/dev/null; then
            echo "" >> "$shell_rc"
            echo "# claude-sandbox" >> "$shell_rc"
            echo "$path_line" >> "$shell_rc"
            log_success "Added to $shell_rc"
        else
            log_info "PATH already configured in $shell_rc"
        fi
    else
        log_warn "Could not detect shell config. Add manually:"
        echo "  $path_line"
    fi

    # Check Claude Code version
    local claude_version="not installed"
    if command -v claude >/dev/null 2>&1; then
        claude_version=$(claude --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' || echo "unknown")
    fi

    echo ""
    echo "========================"
    log_success "claude-sandbox v$installed_version installed"
    echo ""
    echo "  Install dir:  $INSTALL_DIR"
    echo "  Claude Code:  $claude_version"
    echo ""
    echo "Usage:"
    echo "  claude-sandbox init     # Initialize in current project"
    echo "  claude-sandbox check    # Analyze settings & conflicts"
    echo "  claude-sandbox status   # Quick health check"
    echo ""

    if [[ "$claude_version" == "not installed" ]]; then
        log_warn "Claude Code not found. Install from: https://claude.ai/code"
    elif [[ "$(printf '%s\n' "2.0.0" "$claude_version" | sort -V | head -n1)" != "2.0.0" ]]; then
        log_warn "Claude Code $claude_version may not fully support hooks. Upgrade recommended."
    fi

    if [[ -n "$shell_rc" ]]; then
        echo "Restart your shell or run:"
        echo "  source $shell_rc"
    fi
    echo ""
}

main "$@"
