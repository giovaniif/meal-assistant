#!/bin/sh
# Custom n8n entrypoint — imports workflows, credentials, and activates workflows.
# Runs on every restart; all operations are idempotent via fixed UUIDs.
export PATH="/usr/local/bin:$PATH"
set -e

echo "[setup] Importing workflows..."
for f in /workflows/*.json; do
  [ -f "$f" ] || continue
  echo "[setup]   $(basename "$f")"
  /usr/local/bin/n8n import:workflow --input="$f" 2>&1 | grep -Ev '^$|Deprecated' || true
done

echo "[setup] Importing credentials..."

if [ -n "${TELEGRAM_BOT_TOKEN:-}" ]; then
  cat > /tmp/cred-telegram.json << JSONEOF
[{
  "id": "c2d3e4f5-a6b7-89c0-cdef-012345678901",
  "name": "Telegram Bot",
  "type": "telegramApi",
  "data": { "accessToken": "${TELEGRAM_BOT_TOKEN}" }
}]
JSONEOF
  /usr/local/bin/n8n import:credentials --input=/tmp/cred-telegram.json 2>&1 | grep -Ev '^$|Deprecated' || true
  echo "[setup]   Telegram Bot — OK"
else
  echo "[setup]   WARNING: TELEGRAM_BOT_TOKEN not set, skipping Telegram credential"
fi

cat > /tmp/cred-postgres.json << JSONEOF
[{
  "id": "d3e4f5a6-b7c8-90d1-defa-123456789012",
  "name": "Meal Assistant DB",
  "type": "postgres",
  "data": {
    "host": "postgres",
    "port": 5432,
    "database": "${POSTGRES_DB}",
    "user": "${POSTGRES_USER}",
    "password": "${POSTGRES_PASSWORD}",
    "ssl": "disable",
    "sshTunnel": false
  }
}]
JSONEOF
/usr/local/bin/n8n import:credentials --input=/tmp/cred-postgres.json 2>&1 | grep -Ev '^$|Deprecated' || true
echo "[setup]   Meal Assistant DB — OK"

echo "[setup] Starting n8n in background to activate workflows..."
/docker-entrypoint.sh &
N8N_PID=$!

if [ -z "${N8N_API_KEY:-}" ]; then
  echo "[setup] N8N_API_KEY not set — skipping auto-activation."
  echo "[setup]   To enable: create an API key in n8n UI → Settings → API, then add N8N_API_KEY=... to .env"
else
  echo "[setup] Waiting for n8n API to be ready..."
  until node -e "
    const http = require('http');
    http.get({ hostname:'localhost', port:5678, path:'/api/v1/workflows',
      headers:{'X-N8N-API-KEY':'${N8N_API_KEY}'} }, r => process.exit(r.statusCode===200?0:1)
    ).on('error', () => process.exit(1));
  " 2>/dev/null; do
    sleep 3
  done
  echo "[setup]   n8n API is up."

  echo "[setup] Activating workflows..."
  for WORKFLOW_ID in \
    "a0b1c2d3-e4f5-6789-abcd-ef0123456789" \
    "b1c2d3e4-f5a6-789b-bcde-f01234567890"; do
    node -e "
      const http = require('http');
      const req = http.request({ hostname:'localhost', port:5678,
        path:'/api/v1/workflows/${WORKFLOW_ID}/activate', method:'POST',
        headers:{'X-N8N-API-KEY':'${N8N_API_KEY}','Content-Type':'application/json'}
      }, r => process.exit(r.statusCode===200?0:1));
      req.on('error', () => process.exit(1));
      req.write('{}'); req.end();
    " 2>/dev/null && \
      echo "[setup]   Activated ${WORKFLOW_ID}" || \
      echo "[setup]   WARNING: Could not activate ${WORKFLOW_ID}"
  done
fi

echo "[setup] All done. n8n is running."
wait $N8N_PID
