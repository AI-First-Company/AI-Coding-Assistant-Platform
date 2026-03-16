# AI Coding Assistant Platform — Product Spec & Tech Stack

**Version:** 1.0
**Date:** 2026-03-16
**Status:** Draft

---

## Product Overview

An AI-powered coding assistant that automates multi-stage software development tasks. The system connects GitHub issues to an AI-driven pipeline, enabling developers to delegate feature development, code review, and QA to autonomous AI agents — while retaining full visibility and control via GitHub.

### Target User
Individual developers and small engineering teams (2–10 engineers) who want to:
- Accelerate development by delegating well-defined tasks to AI
- Maintain code quality standards through automated review and QA
- Keep their existing GitHub-based workflow unchanged

---

## MVP Features

### Core Pipeline
1. **Issue ingestion** — Developer labels a GitHub issue with `ai-task` or specialized labels; a webhook fires
2. **Design stage** — AI Designer agent produces a design spec (component breakdown, API contract, test scenarios)
3. **Build stage** — Frontend and Backend agents build in parallel, using mock data from the design spec as the shared interface
4. **Integration stage** — Integration agent replaces all mocks with real API calls
5. **QA stage** — QA agent runs tests, finds and fixes bugs, writes missing tests
6. **Review stage** — Code Reviewer agent validates against project conventions (CLAUDE.md), opens a PR

### Developer Controls
- Per-project `CLAUDE.md` with conventions, stack, and constraints that every agent reads before working
- Label-based pipeline selection (`ai-design`, `ai-frontend`, `ai-backend`, `ai-integration`, `ai-qa`, `ai-review`, `ai-task`)
- Automatic dependency blocking (`ai-blocked` label) until prerequisite issues are resolved
- Progress via GitHub issue comments throughout every stage
- `GET /health` endpoint for job queue visibility

### Reliability
- Idempotent pipeline: re-running on same issue checks out existing branch
- Job queue with configurable concurrency limit (default 1)
- Failure recovery: error posted to issue comment, issue re-labeled `ai-task` for retry

---

## Tech Stack

| Layer | Technology | Rationale |
|-------|-----------|-----------|
| **Webhook server** | Node.js / Express (ESM) | Lightweight, fast I/O, easy GitHub webhook handling |
| **AI pipeline** | Python / CrewAI | Multi-agent orchestration with built-in memory |
| **AI model** | Claude Opus (Anthropic API) | Best-in-class code generation and reasoning |
| **Frontend (product being built)** | React / Next.js | Target stack for projects using this tool |
| **Package manager** | pnpm (monorepo) | Fast, disk-efficient, native workspace support |
| **Language** | TypeScript (strict) | Type safety throughout the JS/TS codebase |
| **VCS / CI** | GitHub + gh CLI | Self-hosted, no GitHub Actions dependency |
| **Git operations** | subprocess / execSync (CLI) | Simpler than libgit2, avoids auth complexity |

### AI Provider: Anthropic (Claude Opus)
- Authentication via `ANTHROPIC_API_KEY` env var
- Used for all CrewAI agents
- Future: configurable per-agent model (e.g., Sonnet for QA, Opus for design)

---

## System Boundaries

**In scope for MVP:**
- Webhook receiver and job queue
- 6-agent pipeline (Designer, Frontend, Backend, Integration, QA, Reviewer)
- GitHub issue/PR integration via `gh` CLI
- CLAUDE.md-driven conventions system
- `create-issues.sh` for issue creation from PLAN.md

**Out of scope for MVP:**
- Authentication/multi-tenant SaaS
- Support for GitLab, Bitbucket, etc.
- Real-time UI dashboard
- Custom LLM hosting

---

## Repo Structure

```
webhook/
  server.js         — Express webhook receiver + job queue
  package.json      — ESM, express dependency

crew/
  pipeline.py       — Entry point, orchestrates stages
  agents.py         — Agent registry + pipeline stage definitions
  tools.py          — Shared tools (GitHub, Shell, File R/W)

scripts/
  create-issues.sh  — Parse PLAN.md → GitHub issues with labels

CLAUDE.md           — Project memory (read by every agent)
PLAN.md             — Plan format template
SETUP.md            — Setup guide
PRODUCT_SPEC.md     — This document
```

---

## Environment Variables

| Variable | Required | Description |
|----------|----------|-------------|
| `GITHUB_WEBHOOK_SECRET` | Yes | HMAC secret for signature verification |
| `ANTHROPIC_API_KEY` | Yes | Claude API key |
| `REPO_PATH` | Yes | Absolute path to the target codebase |
| `CREW_PATH` | Yes | Absolute path to the crew/ directory |
| `PORT` | No | Webhook server port (default: 3847) |
| `MAX_CONCURRENT` | No | Max parallel pipeline runs (default: 1) |
| `AGENT_TIMEOUT` | No | Per-agent timeout in seconds (default: varies) |

---

## Success Metrics (MVP)

- Developer can label a GitHub issue and receive a merged PR with no manual intervention for standard features
- Pipeline completes within 60 minutes for a typical feature (< 500 LOC change)
- QA agent catches and fixes at least 80% of issues flagged by manual review
