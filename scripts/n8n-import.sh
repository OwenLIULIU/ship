#!/bin/sh
# ==========================================
# n8n Workflow Auto-Import Script
# ==========================================
# This script runs after n8n starts and imports pre-built workflows
# via the n8n REST API. It is designed to be called by the
# n8n-init service in docker-compose.
#
# It waits for n8n to be fully ready, then imports each .json file
# from the /workflows directory, skipping any that already exist.

set -e

N8N_URL="${N8N_URL:-http://n8n:5678}"
N8N_USER="${N8N_BASIC_AUTH_USER:-admin}"
N8N_PASS="${N8N_BASIC_AUTH_PASSWORD:-admin_password}"
WORKFLOW_DIR="${WORKFLOW_DIR:-/workflows}"

MAX_RETRIES=30
RETRY_INTERVAL=5

echo "[n8n-init] Waiting for n8n to be ready..."
retries=0
while [ $retries -lt $MAX_RETRIES ]; do
    if wget -q -O /dev/null --header="Authorization: Basic $(echo -n "${N8N_USER}:${N8N_PASS}" | base64)" "${N8N_URL}/api/v1/workflows?limit=1" 2>/dev/null; then
        echo "[n8n-init] n8n is ready!"
        break
    fi
    retries=$((retries + 1))
    echo "[n8n-init] n8n not ready yet (attempt ${retries}/${MAX_RETRIES})..."
    sleep $RETRY_INTERVAL
done

if [ $retries -eq $MAX_RETRIES ]; then
    echo "[n8n-init] ERROR: n8n did not become ready in time."
    exit 1
fi

# Get existing workflow names to avoid duplicates
AUTH_HEADER="Authorization: Basic $(echo -n "${N8N_USER}:${N8N_PASS}" | base64)"
existing_workflows=$(wget -q -O - --header="${AUTH_HEADER}" "${N8N_URL}/api/v1/workflows" 2>/dev/null || echo '{"data":[]}')

# Import each workflow file
imported=0
skipped=0
for wf_file in "${WORKFLOW_DIR}"/*.json; do
    [ -f "$wf_file" ] || continue

    wf_name=$(cat "$wf_file" | grep -o '"name"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"name"[[:space:]]*:[[:space:]]*"\([^"]*\)"/\1/')

    if echo "$existing_workflows" | grep -q "\"name\":\"${wf_name}\""; then
        echo "[n8n-init] SKIP: '${wf_name}' already exists"
        skipped=$((skipped + 1))
        continue
    fi

    echo "[n8n-init] Importing: ${wf_name}..."
    response=$(wget -q -O - \
        --header="${AUTH_HEADER}" \
        --header="Content-Type: application/json" \
        --post-file="$wf_file" \
        "${N8N_URL}/api/v1/workflows" 2>&1) || true

    if echo "$response" | grep -q '"id"'; then
        wf_id=$(echo "$response" | grep -o '"id"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"id"[[:space:]]*:[[:space:]]*"\([^"]*\)"/\1/')
        echo "[n8n-init] Activating workflow ${wf_id}..."
        wget -q -O /dev/null \
            --header="${AUTH_HEADER}" \
            --header="Content-Type: application/json" \
            --method=PATCH \
            --body-data='{"active":true}' \
            "${N8N_URL}/api/v1/workflows/${wf_id}" 2>/dev/null || true
        echo "[n8n-init]   OK: '${wf_name}' imported and activated"
        imported=$((imported + 1))
    else
        echo "[n8n-init]   WARN: Failed to import '${wf_name}'"
        echo "[n8n-init]   Response: ${response}"
    fi
done

echo ""
echo "[n8n-init] Done! Imported: ${imported}, Skipped: ${skipped}"
