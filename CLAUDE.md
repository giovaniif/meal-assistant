# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

A Telegram-based meal planning assistant. Every Sunday it generates a weekly menu via Google Gemini, sends it to the user on Telegram for approval, then produces a grocery list and prep instructions. The user can also query or modify the menu at any time via Telegram messages.

Orchestration is handled by **n8n** running in Docker. No other services are needed.

## Tech Stack

- **Orchestrator:** n8n (self-hosted via Docker)
- **AI:** Google Gemini API (Gemini 1.5 Flash/Pro)
- **Messaging:** Telegram Bot API (no self-hosted bridge needed)
- **Database:** PostgreSQL
- **Infrastructure:** Docker Compose

## Architecture

Two n8n workflows:

### Workflow 1 — Weekly Scheduling (Push)
Cron trigger (Sunday 09:00) → check for existing menu (idempotency) → Gemini API (generate JSON menu) → save to DB with `pending` status → send formatted menu via Telegram Bot API.

### Workflow 2 — Interaction Webhook (Pull)
Telegram Trigger node (n8n registers the webhook automatically) → Extract Message (parse text + detect intent) → Switch/Router:
- **APROVADO:** confirm menu in DB → Gemini (grocery list + prep summary) → save → send via Telegram
- **CARDÁPIO / MENU / HOJE:** query DB → format → send
- **MUDAR [X]:** send current menu + request to Gemini → update DB → confirm
- **OVERWRITE:** mark current pending menu as overwritten → re-trigger Workflow 1

All Telegram sends use HTTP Request nodes calling `https://api.telegram.org/bot{TOKEN}/sendMessage` with the `TELEGRAM_BOT_TOKEN` and `TELEGRAM_CHAT_ID` env vars.

## Key Business Rules

- Menus are `pending` until approved; grocery list/prep summary only generated post-approval.
- If a menu already exists for the week, the user is asked to confirm before overwriting.
- Menu changes must preserve ingredient consistency (sent as context to Gemini).
- **Dietary restrictions (in Gemini prompt):** no beans/chickpeas, basic salads only, zero-waste ingredient reuse, at most 2 shopping trips per week.
- Telegram messages use MarkdownV2 format — special chars must be escaped with `\`.

## First-time Setup

```bash
# 1. Get Telegram credentials
#    - Message @BotFather → /newbot → copy token
#    - Message @userinfobot → copy your chat ID

# 2. Copy env and fill in values
cp .env.example .env

# 3. Run setup (starts containers + imports workflows)
./setup.sh
```

After setup, in the n8n UI (`http://localhost:5678`):
1. Create a **Telegram** credential named exactly `Telegram Bot` (paste the bot token).
2. Create a **Postgres** credential named exactly `Meal Assistant DB` (host: `postgres`, port: `5432`, db/user/pass from `.env`).
3. Open each workflow, assign the credentials to the relevant nodes, and **activate** both workflows.

The Telegram Trigger node registers the webhook with Telegram automatically when the workflow is activated.

## Common Commands

```bash
# Start / stop
docker compose up -d
docker compose down

# Logs
docker compose logs -f n8n

# Re-import workflows after editing JSON files
N8N=$(docker compose ps -q n8n)
docker cp n8n-workflows/02-interaction-webhook.json $N8N:/tmp/
docker exec $N8N n8n import:workflow --input=/tmp/02-interaction-webhook.json
```

## Database Schema

`postgres/init.sql` runs automatically on first container start.

| Table | Purpose |
|---|---|
| `weekly_menus` | One row per week; `status`: `pending` → `confirmed` \| `overwritten` |
| `meals` | Individual meal rows (7 days × 4 meal types) linked to a weekly menu |
| `shopping_lists` | Generated after approval; raw JSON + formatted Telegram text |
| `prep_summaries` | Batch-prep instructions generated after approval |

## Environment Variables

See `.env.example`. Key ones:

| Variable | Description |
|---|---|
| `TELEGRAM_BOT_TOKEN` | From @BotFather |
| `TELEGRAM_CHAT_ID` | Your personal Telegram user ID (from @userinfobot) |
| `GEMINI_API_KEY` | Google AI Studio API key |
| `N8N_ENCRYPTION_KEY` | Exactly 32 chars; encrypts stored credentials |
| `N8N_WEBHOOK_URL` | Public URL n8n uses — must be reachable by Telegram |

## n8n Credentials Required

| Credential name | Type | Used by |
|---|---|---|
| `Telegram Bot` | Telegram | Workflow 2 trigger node |
| `Meal Assistant DB` | Postgres | All DB nodes in both workflows |
