#!/bin/bash
# =============================================================================
# GitHub Actions Self-Hosted Runner Setup Script
# Phase 2.5 - Continuous Deployment Infrastructure
#
# Usage: bash scripts/setup_runner.sh <GITHUB_REPO_URL>
# Example: bash scripts/setup_runner.sh https://github.com/OwenLIULIU/harness_test_1
# =============================================================================

set -e

REPO_URL="${1:-}"
RUNNER_DIR="$HOME/actions-runner"
ARCH=$(uname -m)

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info()  { echo -e "${GREEN}[INFO]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# ---- Pre-flight checks ----
if [ -z "$REPO_URL" ]; then
    echo "============================================="
    echo "  GitHub Actions Self-Hosted Runner Setup"
    echo "============================================="
    echo ""
    echo "Usage: bash $0 <GITHUB_REPO_URL>"
    echo ""
    echo "Example:"
    echo "  bash $0 https://github.com/OwenLIULIU/harness_test_1"
    echo ""
    echo "Prerequisites:"
    echo "  1. Docker must be installed and running"
    echo "  2. You need admin access to the GitHub repository"
    echo ""
    exit 1
fi

# Extract owner/repo from URL
REPO_PATH=$(echo "$REPO_URL" | sed 's|https://github.com/||' | sed 's|\.git$||' | sed 's|/$||')
if [ -z "$REPO_PATH" ]; then
    error "Invalid GitHub URL: $REPO_URL"
fi

info "Target repository: $REPO_PATH"

# ---- Check if runner already exists ----
if [ -d "$RUNNER_DIR" ] && [ -f "$RUNNER_DIR/.runner" ]; then
    warn "Runner already installed at $RUNNER_DIR"
    echo ""
    read -p "Do you want to reinstall? (y/N) " -n 1 -r
    echo ""
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        info "Skipping installation. To start the runner, run:"
        echo "  cd $RUNNER_DIR && ./run.sh"
        exit 0
    fi
fi

# ---- Determine architecture ----
case "$ARCH" in
    x86_64)  RUNNER_ARCH="x64" ;;
    arm64)   RUNNER_ARCH="arm64" ;;
    aarch64) RUNNER_ARCH="arm64" ;;
    *)       error "Unsupported architecture: $ARCH" ;;
esac

OS=$(uname -s | tr '[:upper:]' '[:lower:]')
info "Detected platform: ${OS}-${RUNNER_ARCH}"

# ---- Download runner ----
info "Downloading GitHub Actions Runner..."
mkdir -p "$RUNNER_DIR"
cd "$RUNNER_DIR"

# Get latest runner version
RUNNER_VERSION=$(curl -s https://api.github.com/repos/actions/runner/releases/latest | grep '"tag_name"' | sed 's/.*"v\(.*\)".*/\1/')
if [ -z "$RUNNER_VERSION" ]; then
    RUNNER_VERSION="2.321.0"
    warn "Could not detect latest version, using $RUNNER_VERSION"
fi

RUNNER_FILE="actions-runner-${OS}-${RUNNER_ARCH}-${RUNNER_VERSION}.tar.gz"
RUNNER_URL="https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/${RUNNER_FILE}"

if [ ! -f "$RUNNER_FILE" ]; then
    curl -o "$RUNNER_FILE" -L "$RUNNER_URL"
    tar xzf "$RUNNER_FILE"
    info "Runner v${RUNNER_VERSION} downloaded and extracted"
else
    info "Runner package already exists, skipping download"
fi

# ---- Guide user through registration ----
echo ""
echo "============================================="
echo "  Runner Registration"
echo "============================================="
echo ""
echo "To register this runner, you need a registration token from GitHub."
echo ""
echo "Steps:"
echo "  1. Open: https://github.com/${REPO_PATH}/settings/actions/runners/new"
echo "  2. Copy the token shown in the 'Configure' section"
echo "  3. Paste it below"
echo ""
read -p "Registration token: " REG_TOKEN

if [ -z "$REG_TOKEN" ]; then
    error "Registration token is required"
fi

# ---- Configure runner ----
info "Configuring runner..."
./config.sh \
    --url "https://github.com/${REPO_PATH}" \
    --token "$REG_TOKEN" \
    --name "harness-local-runner" \
    --labels "self-hosted,harness" \
    --work "_work" \
    --replace \
    --unattended

info "Runner configured successfully!"

# ---- Start runner ----
echo ""
echo "============================================="
echo "  Runner Ready!"
echo "============================================="
echo ""
echo "To start the runner (foreground):"
echo "  cd $RUNNER_DIR && ./run.sh"
echo ""
echo "To install as a system service (recommended):"
echo "  cd $RUNNER_DIR && sudo ./svc.sh install && sudo ./svc.sh start"
echo ""
echo "To check status:"
echo "  cd $RUNNER_DIR && sudo ./svc.sh status"
echo ""

read -p "Start the runner now in foreground? (Y/n) " -n 1 -r
echo ""
if [[ ! $REPLY =~ ^[Nn]$ ]]; then
    info "Starting runner... (Press Ctrl+C to stop)"
    ./run.sh
fi
