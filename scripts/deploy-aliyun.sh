#!/usr/bin/env bash
# ==========================================
# Harness 阿里云 ECS 一键部署脚本
# ==========================================
# Prerequisites:
#   - An Alibaba Cloud ECS instance (Ubuntu 22.04+ recommended, 4vCPU/8GB RAM minimum)
#   - SSH access configured
#   - Domain DNS records pointing to the ECS public IP:
#       app.yourdomain.com  → ECS IP
#       api.yourdomain.com  → ECS IP
#       n8n.yourdomain.com  → ECS IP
#
# Usage:
#   bash scripts/deploy-aliyun.sh <ecs-ip> [ssh-key-path]
#
# Example:
#   bash scripts/deploy-aliyun.sh 47.96.xxx.xxx ~/.ssh/id_rsa

set -euo pipefail

ECS_IP="${1:?Usage: deploy-aliyun.sh <ecs-ip> [ssh-key-path]}"
SSH_KEY="${2:-$HOME/.ssh/id_rsa}"
SSH_USER="${SSH_USER:-root}"
REMOTE_DIR="/opt/harness"

# --- Colors ---
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'
info() { echo -e "${BLUE}[INFO]${NC} $*"; }
ok()   { echo -e "${GREEN}[  OK]${NC} $*"; }

SSH_CMD="ssh -i $SSH_KEY -o StrictHostKeyChecking=no ${SSH_USER}@${ECS_IP}"
SCP_CMD="scp -i $SSH_KEY -o StrictHostKeyChecking=no"

echo ""
echo "  🚀 Harness Cloud Deployment"
echo "  Target: ${SSH_USER}@${ECS_IP}"
echo ""

# Step 1: Install Docker on remote host
info "Step 1/5: Installing Docker..."
$SSH_CMD << 'REMOTE_SCRIPT'
if command -v docker &>/dev/null; then
    echo "Docker already installed: $(docker --version)"
else
    # Use Alibaba Cloud mirror for faster installation in China
    curl -fsSL https://mirrors.aliyun.com/docker-ce/linux/ubuntu/gpg | apt-key add -
    add-apt-repository "deb [arch=amd64] https://mirrors.aliyun.com/docker-ce/linux/ubuntu $(lsb_release -cs) stable"
    apt-get update -qq
    apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin
    systemctl enable docker
    systemctl start docker
    echo "Docker installed: $(docker --version)"
fi
REMOTE_SCRIPT
ok "Docker ready"

# Step 2: Create project directory
info "Step 2/5: Creating project directory..."
$SSH_CMD "mkdir -p ${REMOTE_DIR}/scripts ${REMOTE_DIR}/postgres-init ${REMOTE_DIR}/agents"
ok "Directory created: ${REMOTE_DIR}"

# Step 3: Upload project files
info "Step 3/5: Uploading project files..."
# Core configs
$SCP_CMD docker-compose.prod.yml "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/docker-compose.yml"
$SCP_CMD Caddyfile "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/Caddyfile"
$SCP_CMD .env "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/.env"

# n8n workflows
$SCP_CMD sentry_sre_n8n_workflow.json "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/"
$SCP_CMD pr_reviewer_n8n_workflow.json "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/"

# Scripts
$SCP_CMD scripts/n8n-import.sh "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/scripts/"
$SSH_CMD "chmod +x ${REMOTE_DIR}/scripts/n8n-import.sh"

# PostgreSQL init scripts
if [ -d "postgres-init" ]; then
    $SCP_CMD -r postgres-init/* "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/postgres-init/"
fi

# Multica source (for build)
info "  Syncing Multica source code..."
rsync -avz --delete \
    -e "ssh -i $SSH_KEY -o StrictHostKeyChecking=no" \
    --exclude '.git' \
    --exclude 'node_modules' \
    --exclude '.next' \
    multica/ "${SSH_USER}@${ECS_IP}:${REMOTE_DIR}/multica/"

ok "Files uploaded"

# Step 4: Configure Docker registry mirror (Alibaba Cloud)
info "Step 4/5: Configuring Docker mirror..."
$SSH_CMD << 'REMOTE_SCRIPT'
mkdir -p /etc/docker
cat > /etc/docker/daemon.json << 'EOF'
{
    "registry-mirrors": [
        "https://mirror.ccs.tencentyun.com",
        "https://docker.mirrors.ustc.edu.cn"
    ],
    "log-driver": "json-file",
    "log-opts": {
        "max-size": "50m",
        "max-file": "3"
    }
}
EOF
systemctl restart docker
REMOTE_SCRIPT
ok "Docker mirror configured"

# Step 5: Build and start
info "Step 5/5: Building and starting services..."
$SSH_CMD "cd ${REMOTE_DIR} && docker compose up -d --build"
ok "All services started!"

echo ""
echo "  ✅ Deployment complete!"
echo ""
echo "  Next steps:"
echo "    1. Ensure DNS records point to ${ECS_IP}:"
echo "       - app.yourdomain.com → ${ECS_IP}"
echo "       - api.yourdomain.com → ${ECS_IP}"
echo "       - n8n.yourdomain.com → ${ECS_IP}"
echo "    2. Update FRONTEND_ORIGIN in .env to https://app.yourdomain.com"
echo "    3. Caddy will auto-obtain TLS certificates once DNS propagates"
echo ""
echo "  Monitor logs:"
echo "    ssh ${SSH_USER}@${ECS_IP} 'cd ${REMOTE_DIR} && docker compose logs -f'"
echo ""
