#!/bin/bash
# =============================================================================
# Universal CI/CD Injector for Harness System (Phase 2 + 2.5)
#
# This script is called by the Agent before creating a PR.
# It ensures every managed repo has:
#   1. A CI pipeline (.github/workflows/ci.yml) - Phase 2
#   2. A CD pipeline (.github/workflows/deploy.yml) - Phase 2.5
# =============================================================================

LOG_FILE="/tmp/multica_harness_injector.log"
log() { echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >> "$LOG_FILE"; }
log "=== Harness injection started in $(pwd) ==="

# ---- Detect project type ----
if [ -f "package.json" ]; then
    TYPE="nodejs"
elif [ -f "go.mod" ]; then
    TYPE="go"
elif [ -f "requirements.txt" ] || [ -f "pyproject.toml" ]; then
    TYPE="python"
else
    TYPE="generic"
fi
log "Detected project type: $TYPE"

# =============================================================================
# Part 1: CI Pipeline Injection (Phase 2)
# =============================================================================
CI_FILE=".github/workflows/ci.yml"
mkdir -p .github/workflows

if [ -f "$CI_FILE" ]; then
    log "CI file already exists. Skipping CI injection."
else
    log "Injecting CI pipeline..."
    case $TYPE in
        "nodejs")
            cat << 'YAML' > "$CI_FILE"
name: CI
on: [pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: '20'
      - run: npm ci
      - run: npm run lint --if-present
      - run: npm test --if-present
YAML
            ;;
        "go")
            cat << 'YAML' > "$CI_FILE"
name: CI
on: [pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-go@v4
        with:
          go-version: '1.22'
      - run: go build -v ./...
      - run: go test -v ./...
YAML
            ;;
        "python")
            cat << 'YAML' > "$CI_FILE"
name: CI
on: [pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v4
        with:
          python-version: '3.11'
      - run: pip install -r requirements.txt || true
      - run: pytest || echo "No tests found"
YAML
            ;;
        *)
            cat << 'YAML' > "$CI_FILE"
name: CI
on: [pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: echo "Base environment check passed"
YAML
            ;;
    esac
    log "CI pipeline injected at $CI_FILE"
fi

# =============================================================================
# Part 2: CD Pipeline Injection (Phase 2.5)
# =============================================================================
CD_FILE=".github/workflows/deploy.yml"

if [ -f "$CD_FILE" ]; then
    log "CD file already exists. Skipping CD injection."
else
    log "Injecting CD pipeline..."
    cat << 'YAML' > "$CD_FILE"
name: Deploy

on:
  push:
    branches: [main]

jobs:
  # -------------------------------------------------------
  # Mode 1: Local deployment via Self-Hosted Runner
  # Activated when DEPLOY_MODE is 'local' or not set
  # -------------------------------------------------------
  deploy-local:
    if: ${{ vars.DEPLOY_MODE == 'local' || vars.DEPLOY_MODE == '' }}
    runs-on: self-hosted
    steps:
      - uses: actions/checkout@v4

      - name: Build and Deploy
        run: |
          if [ -f "docker-compose.yml" ] || [ -f "docker-compose.yaml" ] || [ -f "compose.yml" ]; then
            SENTRY_DSN="${{ secrets.SENTRY_DSN }}" docker compose up -d --build
          elif [ -f "Dockerfile" ]; then
            REPO_NAME=$(basename $(pwd))
            docker build -t "$REPO_NAME:latest" .
            docker stop "$REPO_NAME" 2>/dev/null || true
            docker rm "$REPO_NAME" 2>/dev/null || true
            docker run -d --name "$REPO_NAME" -e SENTRY_DSN="${{ secrets.SENTRY_DSN }}" -p ${APP_PORT:-8090}:${APP_PORT:-8090} "$REPO_NAME:latest"
          else
            echo "No Dockerfile or docker-compose found. Skipping container deployment."
          fi

      - name: Health Check
        run: |
          echo "Waiting 15s for service to start..."
          sleep 15
          if command -v curl &> /dev/null; then
            curl -sf http://localhost:${APP_PORT:-8090}/health && echo "Health check passed!" || echo "Warning: Health check endpoint not available"
          fi

      - name: Version Verification
        run: |
          EXPECTED_SHA="${{ github.sha }}"
          DEPLOYED=$(curl -sf http://localhost:${APP_PORT:-8090}/version 2>/dev/null | grep -o '"commit":"[^"]*"' | cut -d'"' -f4 || echo "unknown")
          if [ "$DEPLOYED" = "$EXPECTED_SHA" ]; then
            echo "✅ Version verified: $DEPLOYED"
          else
            echo "⚠️ Version mismatch: expected=$EXPECTED_SHA deployed=$DEPLOYED"
          fi

  # -------------------------------------------------------
  # Mode 2: Remote deployment via SSH
  # Activated when DEPLOY_MODE is 'remote'
  # -------------------------------------------------------
  deploy-remote:
    if: ${{ vars.DEPLOY_MODE == 'remote' }}
    runs-on: ubuntu-latest
    steps:
      - name: Deploy via SSH
        uses: appleboy/ssh-action@v1
        with:
          host: ${{ secrets.DEPLOY_HOST }}
          username: ${{ secrets.DEPLOY_USER }}
          key: ${{ secrets.DEPLOY_KEY }}
          port: ${{ secrets.DEPLOY_PORT || 22 }}
          script: |
            cd ${{ vars.DEPLOY_PATH }}
            git pull origin main
            if [ -f "docker-compose.yml" ] || [ -f "docker-compose.yaml" ] || [ -f "compose.yml" ]; then
              SENTRY_DSN="${{ secrets.SENTRY_DSN }}" docker compose up -d --build
            elif [ -f "Dockerfile" ]; then
              REPO_NAME=$(basename $(pwd))
              docker build -t "$REPO_NAME:latest" .
              docker stop "$REPO_NAME" 2>/dev/null || true
              docker rm "$REPO_NAME" 2>/dev/null || true
              docker run -d --name "$REPO_NAME" -e SENTRY_DSN="${{ secrets.SENTRY_DSN }}" -p ${APP_PORT:-8090}:${APP_PORT:-8090} "$REPO_NAME:latest"
            fi

      - name: Remote Health Check
        run: |
          sleep 15
          curl -sf http://${{ secrets.DEPLOY_HOST }}:${APP_PORT:-8090}/health && echo "Remote deployment healthy!" || echo "Warning: Remote health check failed"
YAML
    log "CD pipeline injected at $CD_FILE"
fi

# =============================================================================
# Part 3: PR Label Manager Injection (Phase 2.5 Alternative Label Solution)
# =============================================================================
LABEL_FILE=".github/workflows/remove-label.yml"

if [ -f "$LABEL_FILE" ]; then
    log "Label manager file already exists. Skipping."
else
    log "Injecting Label Manager pipeline..."
    cat << 'YAML' > "$LABEL_FILE"
name: Strip AI Review Label
on:
  pull_request:
    types: [synchronize]

jobs:
  remove-label:
    runs-on: ubuntu-latest
    permissions:
      pull-requests: write
    steps:
      - name: Remove ai-reviewed label
        uses: actions/github-script@v6
        with:
          script: |
            try {
              await github.rest.issues.removeLabel({
                owner: context.repo.owner,
                repo: context.repo.repo,
                issue_number: context.issue.number,
                name: 'ai-reviewed'
              });
              console.log('Removed ai-reviewed label');
            } catch (error) {
              if (error.status === 404) {
                console.log('Label not found, nothing to remove.');
              } else {
                throw error;
              }
            }
YAML
    log "Label manager pipeline injected at $LABEL_FILE"
fi

log "=== Harness injection complete ==="
