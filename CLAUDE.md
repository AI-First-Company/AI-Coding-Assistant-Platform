# Project Overview

AI-powered coding assistant that automates multi-stage software development via GitHub issues and a CrewAI pipeline. Developer labels an issue → webhook fires → AI agents design, build, test, and open a PR.

# Architecture

```
GitHub Issue (labeled ai-task)
  → GitHub Webhook → webhook/server.js (Express, port 3847)
    → spawns: python3 crew/pipeline.py --issue N --repo owner/repo --label ai-task --repo-path /path
      → CrewAI multi-agent pipeline:
          Stage 1: Designer Agent → docs/design-spec-{N}.md
          Stage 2: Frontend Agent + Backend Agent (parallel)
          Stage 3: Integration Agent
          Stage 4: QA Agent
          Stage 5: Code Reviewer Agent → opens PR
      → Each agent posts GitHub issue comments for progress
      → CLAUDE.md decisions log updated after each stage
```

# Stack

| Layer | Technology |
|-------|-----------|
| Webhook server | Node.js 20+ / Express 4 (ESM) |
| AI pipeline | Python 3.12 / CrewAI |
| AI model | Claude Opus (ANTHROPIC_API_KEY) |
| Package manager | pnpm 8 (monorepo) |
| Python deps | pip + .venv |
| VCS | GitHub + gh CLI |

# Repo Structure

```
webhook/
  server.js           Express webhook + job queue
  package.json        type: module, express dep
  .env.example        env var template
  eslint.config.js    JS linting rules

crew/
  pipeline.py         Entry point, orchestrates stages
  agents.py           Agent registry + PIPELINE_STAGES
  tools.py            BaseTool subclasses (GitHub, Shell, File)
  requirements.txt    Python dependencies
  pyproject.toml      ruff + pytest config
  .env.example        env var template

scripts/
  create-issues.sh    Parse PLAN.md → gh issue create

.husky/pre-commit     lint-staged on commit
Makefile              make install / lint / test / ci
SETUP.md              Developer setup guide
PRODUCT_SPEC.md       Product spec and decisions
CLAUDE.md             This file
```

# Conventions

## JavaScript (webhook/)
- ESM only (`"type": "module"`)
- No TypeScript in webhook (plain JS with JSDoc if needed)
- `const` over `let`; avoid `var`
- Async/await over callbacks
- Error handling: always `try/catch` around subprocess spawns and webhook parsing
- Test files: `tests/**/*.test.js` using Node built-in test runner (`node:test`)

## Python (crew/)
- Python 3.12+
- All agents extend CrewAI `Agent`/`Task`
- All tools extend `crewai.tools.BaseTool`
- Type hints on all function signatures
- Ruff for linting + formatting (line length 100)
- Test files: `crew/tests/test_*.py` using pytest

## Git
- Branch naming: `ai/issue-{N}` for AI-generated branches, `feat/{name}` for humans
- Commit messages: imperative mood, max 72 chars subject line
- PRs include "Closes #{issue}" in body
- All AI commits include `Co-Authored-By: Paperclip <noreply@paperclip.ing>`

# Commands

```bash
make install        # Install all deps (Node + Python)
make ci             # Full CI: lint + typecheck + test
make lint           # Lint JS and Python
make test           # Run all tests
make start-webhook  # Start webhook server
make dev-webhook    # Start with --watch (auto-reload)
```

# Env Vars

| Variable | Required | Description |
|----------|----------|-------------|
| `GITHUB_WEBHOOK_SECRET` | Yes | HMAC SHA-256 webhook secret |
| `ANTHROPIC_API_KEY` | Yes | Claude API key |
| `REPO_PATH` | Yes | Absolute path to target codebase |
| `CREW_PATH` | Yes | Absolute path to crew/ directory |
| `PORT` | No | Webhook port (default: 3847) |
| `MAX_CONCURRENT` | No | Max parallel runs (default: 1) |
| `AGENT_TIMEOUT` | No | Per-agent timeout in seconds |

# Never Do This

- Do not use GitHub Actions (fully self-hosted)
- Do not use CommonJS (`require()`) in webhook/ — it is ESM
- Do not use `rm -rf /` or equivalent dangerous shell commands in tools
- Do not hardcode API keys or secrets
- Do not commit `.env` files
- Do not use `sudo` in any automated script

# Decisions Log

| Date | Decision | Reason |
|------|----------|--------|
| 2026-03-16 | Self-hosted only for MVP | No platform lock-in, privacy, direct control |
| 2026-03-16 | CLAUDE.md as conventions contract | Persistent, version-controlled, readable by both humans and AI |
| 2026-03-16 | Label-based pipeline routing | Flexible, works with existing GitHub issue workflow |
| 2026-03-16 | Mock data in Stage 2 | Enables parallel FE/BE work; API contract from design spec is the interface |
| 2026-03-16 | pnpm monorepo (single webhook workspace) | Consistent tooling; easy to add more JS packages later |

# AI Agent Instructions

When you work on this project:
1. **Read this file first** — conventions override your defaults
2. **Read the design spec** (`docs/design-spec-{N}.md`) before touching any code
3. **Check existing tests** before writing new ones to avoid duplication
4. **Run lint + tests** after every meaningful change: `make ci`
5. **Post a GitHub issue comment** at start and end of your work with a brief status
6. **Update Decisions Log above** if you make an architectural decision
7. **Never push to main directly** — always work on `ai/issue-{N}` branch
