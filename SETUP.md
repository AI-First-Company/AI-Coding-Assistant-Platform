# Setup Guide

## Prerequisites

- **Node.js** ≥ 20
- **pnpm** ≥ 8 (`npm install -g pnpm`)
- **Python** ≥ 3.12
- **gh CLI** (authenticated: `gh auth login`)
- An **Anthropic API key**
- A GitHub repo with webhook configured to send `issues` events to your server

---

## 1. Install Dependencies

```bash
make install
```

This creates `.venv` for Python and installs Node packages via pnpm.

---

## 2. Configure Environment

```bash
# Webhook server
cp webhook/.env.example webhook/.env
# Edit webhook/.env: set GITHUB_WEBHOOK_SECRET, REPO_PATH, CREW_PATH

# CrewAI pipeline
cp crew/.env.example crew/.env
# Edit crew/.env: set ANTHROPIC_API_KEY
```

---

## 3. Configure GitHub Webhook

In your GitHub repo → Settings → Webhooks → Add webhook:
- **Payload URL:** `http://your-server:3847/webhook`
- **Content type:** `application/json`
- **Secret:** same value as `GITHUB_WEBHOOK_SECRET`
- **Events:** Issues

---

## 4. Start the Webhook Server

```bash
make start-webhook
# Or for development with auto-reload:
make dev-webhook
```

---

## 5. Trigger a Pipeline Run

1. Create a GitHub issue in your repo
2. Add label `ai-task` (or `ai-design`, `ai-frontend`, etc.)
3. Watch the webhook server logs and issue comments for progress

---

## Running CI Locally

```bash
make ci      # lint + typecheck + test
make lint    # lint only
make test    # tests only
```

---

## Project Structure

```
webhook/         Node.js Express webhook server + job queue
crew/            Python CrewAI multi-agent pipeline
  pipeline.py    Entry point
  agents.py      Agent definitions
  tools.py       Shared tools
scripts/         Utility scripts
  create-issues.sh  PLAN.md → GitHub issues
CLAUDE.md        Project conventions (read by AI agents)
PRODUCT_SPEC.md  Product spec and tech stack decisions
Makefile         Dev commands
```
