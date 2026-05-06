#!/usr/bin/env bash
# ==========================================
# Harness 一键初始化脚本
# ==========================================
# Usage: bash scripts/setup.sh
#
# This script:
# 1. Creates .env from .env.example if not exists
# 2. Auto-generates secure random secrets (JWT, n8n encryption key, DB password)
# 3. Guides the user through required configuration
# 4. Validates the configuration
# 5. Starts the full stack

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"
ENV_FILE="$PROJECT_ROOT/.env"
ENV_EXAMPLE="$PROJECT_ROOT/.env.example"

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color
BOLD='\033[1m'

info()  { echo -e "${BLUE}[INFO]${NC} $*"; }
ok()    { echo -e "${GREEN}[  OK]${NC} $*"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[FAIL]${NC} $*"; }

# --- Helpers ---
generate_secret() {
    # Generate a 32-character random hex string
    if command -v openssl &>/dev/null; then
        openssl rand -hex 16
    elif command -v python3 &>/dev/null; then
        python3 -c "import secrets; print(secrets.token_hex(16))"
    else
        # Fallback: use /dev/urandom
        head -c 16 /dev/urandom | xxd -p 2>/dev/null || cat /dev/urandom | tr -dc 'a-f0-9' | head -c 32
    fi
}

replace_in_env() {
    local key="$1"
    local value="$2"
    if [[ "$(uname)" == "Darwin" ]]; then
        sed -i '' "s|^${key}=.*|${key}=${value}|" "$ENV_FILE"
    else
        sed -i "s|^${key}=.*|${key}=${value}|" "$ENV_FILE"
    fi
}

get_env_value() {
    local key="$1"
    grep "^${key}=" "$ENV_FILE" 2>/dev/null | cut -d'=' -f2-
}

# ==========================================
# Main
# ==========================================
echo ""
echo -e "${BOLD}${CYAN}"
echo "  ╔═══════════════════════════════════════════╗"
echo "  ║         🚀 Harness Setup Wizard           ║"
echo "  ║     Autonomous DevOps Platform            ║"
echo "  ╚═══════════════════════════════════════════╝"
echo -e "${NC}"
echo ""

# Step 1: Create .env
if [ -f "$ENV_FILE" ]; then
    warn ".env file already exists."
    read -p "  Overwrite with fresh template? (y/N): " overwrite
    if [[ "$overwrite" =~ ^[Yy]$ ]]; then
        cp "$ENV_EXAMPLE" "$ENV_FILE"
        ok "Replaced .env with fresh template."
    else
        info "Keeping existing .env file."
    fi
else
    cp "$ENV_EXAMPLE" "$ENV_FILE"
    ok "Created .env from template."
fi

# Step 2: Auto-generate secrets
echo ""
info "Generating secure random secrets..."

jwt_secret=$(generate_secret)
replace_in_env "JWT_SECRET" "$jwt_secret"
ok "JWT_SECRET generated"

n8n_key=$(generate_secret)
replace_in_env "N8N_ENCRYPTION_KEY" "$n8n_key"
ok "N8N_ENCRYPTION_KEY generated"

db_pass="pg_$(generate_secret)"
replace_in_env "POSTGRES_PASSWORD" "$db_pass"
ok "POSTGRES_PASSWORD generated"

n8n_pass="n8n_$(generate_secret | head -c 12)"
replace_in_env "N8N_BASIC_AUTH_PASSWORD" "$n8n_pass"
ok "N8N_BASIC_AUTH_PASSWORD generated"

# Step 3: Interactive configuration
echo ""
echo -e "${BOLD}--- Required Configuration ---${NC}"
echo ""

# LLM API Key
current_llm=$(get_env_value "OPENAI_API_KEY")
if [[ "$current_llm" == "CHANGEME_your_llm_api_key" || -z "$current_llm" ]]; then
    echo -e "${YELLOW}LLM API Key is required for AI agents and code review.${NC}"
    echo "  Supported providers: DeepSeek, OpenAI, 通义千问, etc."
    read -p "  Enter your LLM API Key: " llm_key
    if [ -n "$llm_key" ]; then
        replace_in_env "OPENAI_API_KEY" "$llm_key"
        ok "OPENAI_API_KEY configured"
    else
        warn "Skipped. You must set OPENAI_API_KEY manually before starting."
    fi
else
    ok "OPENAI_API_KEY already configured"
fi

# LLM Base URL
echo ""
echo "  Select LLM provider:"
echo "    1) DeepSeek (default)"
echo "    2) OpenAI"
echo "    3) Custom URL"
read -p "  Choice [1]: " llm_choice
case "${llm_choice:-1}" in
    1)
        replace_in_env "OPENAI_BASE_URL" "https://api.deepseek.com"
        replace_in_env "OPENAI_MODEL_NAME" "deepseek-chat"
        ok "Using DeepSeek"
        ;;
    2)
        replace_in_env "OPENAI_BASE_URL" "https://api.openai.com/v1"
        replace_in_env "OPENAI_MODEL_NAME" "gpt-4o"
        ok "Using OpenAI"
        ;;
    3)
        read -p "  Enter base URL: " custom_url
        read -p "  Enter model name: " custom_model
        replace_in_env "OPENAI_BASE_URL" "$custom_url"
        replace_in_env "OPENAI_MODEL_NAME" "$custom_model"
        ok "Using custom LLM"
        ;;
esac

# GitHub Token
echo ""
current_gh=$(get_env_value "GITHUB_TOKEN")
if [[ "$current_gh" == "CHANGEME_github_pat" || -z "$current_gh" ]]; then
    echo -e "${YELLOW}GitHub Personal Access Token is required.${NC}"
    echo "  Create at: https://github.com/settings/tokens"
    echo "  Required scopes: repo, workflow"
    read -p "  Enter your GitHub PAT: " gh_token
    if [ -n "$gh_token" ]; then
        replace_in_env "GITHUB_TOKEN" "$gh_token"
        ok "GITHUB_TOKEN configured"
    else
        warn "Skipped. You must set GITHUB_TOKEN manually."
    fi
else
    ok "GITHUB_TOKEN already configured"
fi

# GitHub username
current_user=$(get_env_value "GITHUB_USER")
if [[ "$current_user" == "CHANGEME_github_username" || -z "$current_user" ]]; then
    read -p "  Enter your GitHub username: " gh_user
    if [ -n "$gh_user" ]; then
        replace_in_env "GITHUB_USER" "$gh_user"
        ok "GITHUB_USER configured"
    fi
else
    ok "GITHUB_USER already configured ($current_user)"
fi

# Step 4: Summary
echo ""
echo -e "${BOLD}--- Configuration Summary ---${NC}"
echo ""
echo "  Database Password:  ****$(echo "$db_pass" | tail -c 8)"
echo "  JWT Secret:         ****$(echo "$jwt_secret" | tail -c 8)"
echo "  n8n Password:       $n8n_pass"
echo "  LLM Provider:       $(get_env_value 'OPENAI_BASE_URL')"
echo "  GitHub User:        $(get_env_value 'GITHUB_USER')"
echo ""
echo -e "  ${CYAN}Multica Frontend:  http://localhost:$(get_env_value 'FRONTEND_PORT')${NC}"
echo -e "  ${CYAN}Multica API:       http://localhost:$(get_env_value 'PORT')${NC}"
echo -e "  ${CYAN}n8n Dashboard:     http://localhost:$(get_env_value 'N8N_PORT')${NC}"
echo ""

# Step 5: Optionally start
read -p "Start Harness now? (Y/n): " start_now
if [[ ! "$start_now" =~ ^[Nn]$ ]]; then
    info "Starting Harness..."
    cd "$PROJECT_ROOT"
    docker compose up -d --build
    echo ""
    ok "Harness is running! 🚀"
    echo ""
    echo -e "  ${BOLD}Next steps:${NC}"
    echo "  1. Open Multica at http://localhost:$(get_env_value 'FRONTEND_PORT')"
    echo "  2. Register an account and create a Workspace"
    echo "  3. Create an Agent and note its ID"
    echo "  4. Update DEFAULT_AGENT_ID and DEFAULT_WORKSPACE_ID in .env"
    echo "  5. Import n8n workflows at http://localhost:$(get_env_value 'N8N_PORT')"
    echo ""
else
    ok "Setup complete. Run 'docker compose up -d --build' when ready."
fi
