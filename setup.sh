#!/usr/bin/env bash
set -euo pipefail

# ---------------------------------------------------------------------------
# Meal Assistant – first-time setup script
# ---------------------------------------------------------------------------

echo "==> Checking dependencies..."
command -v docker >/dev/null 2>&1 || { echo "Docker is required but not installed. Aborting."; exit 1; }
docker compose version >/dev/null 2>&1 || { echo "Docker Compose v2 is required. Aborting."; exit 1; }

if [ ! -f .env ]; then
  cp .env.example .env
  echo "==> .env created from .env.example — fill in your credentials before continuing."
  exit 0
fi

echo "==> Starting services..."
docker compose up -d

echo "==> Waiting for n8n to be ready..."
until curl -sf http://localhost:5678/healthz >/dev/null 2>&1; do
  sleep 3
done
echo "    n8n is up."

echo ""
echo "Setup complete!"
echo ""
echo "  n8n UI → http://localhost:5678"
echo ""
echo "Workflows and credentials were imported automatically on startup."
echo ""
echo "One remaining step:"
echo "  Open the 'Meal Assistant – Interaction Webhook' workflow and activate it."
echo "  This registers the Telegram webhook so the bot can receive messages."
echo ""
echo "Note: for Telegram to reach your n8n, the N8N_WEBHOOK_URL in .env must be"
echo "a publicly accessible URL (not localhost). Use ngrok or a public server."
