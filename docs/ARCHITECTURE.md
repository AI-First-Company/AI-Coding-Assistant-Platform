# Architecture Decision Record — AI Coding Assistant Platform

**Status:** Accepted
**Date:** 2026-03-16

---

## System Overview

The platform consists of two cooperating services connected by a process spawn interface:

1. **Webhook Server** (`webhook/server.js`) — receives GitHub events, manages a job queue, and spawns the pipeline process
2. **AI Pipeline** (`crew/pipeline.py`) — a multi-agent CrewAI process that reads issue context, performs staged development work, and commits results to GitHub

```
┌─────────────────────────────────────────────────────────────────┐
│ GitHub                                                           │
│   issues/labeled event ──► Webhook ──► Webhook Server (3847)    │
│   PR comments ◄──────────────────────── gh CLI (in pipeline)    │
│   Issue comments ◄───────────────────── gh CLI (in pipeline)    │
└─────────────────────────────────────────────────────────────────┘
               │
               ▼
┌─────────────────────────────────────────────────────────────────┐
│ Webhook Server (webhook/server.js)                              │
│                                                                  │
│  ┌──────────────┐    ┌───────────────┐    ┌──────────────────┐  │
│  │ Webhook      │    │ Job Queue     │    │ Runner           │  │
│  │ Receiver     │───►│ (in-memory)   │───►│ (spawn process)  │  │
│  │              │    │ MAX_CONCURRENT│    │                  │  │
│  └──────────────┘    └───────────────┘    └──────────────────┘  │
│                                                  │               │
│  GET /health ◄─────────────────────────────────  │               │
└─────────────────────────────────────────────────│───────────────┘
                                                   │
                                                   ▼
┌─────────────────────────────────────────────────────────────────┐
│ AI Pipeline Process (crew/pipeline.py)                          │
│                                                                  │
│  pipeline.py                                                     │
│    │                                                             │
│    ├── Read issue via gh CLI                                     │
│    ├── Determine pipeline type from label                        │
│    ├── Create/checkout branch ai/issue-{N}                       │
│    │                                                             │
│    ├── Stage 1: Designer Agent                                   │
│    │     └── writes docs/design-spec-{N}.md                     │
│    │                                                             │
│    ├── Stage 2: Frontend Agent ──┐ (ThreadPoolExecutor)         │
│    │           Backend Agent  ───┘ (parallel)                   │
│    │                                                             │
│    ├── Stage 3: Integration Agent                                │
│    │                                                             │
│    ├── Stage 4: QA Agent                                         │
│    │                                                             │
│    ├── Stage 5: Code Reviewer Agent                              │
│    │     └── opens PR via gh CLI                                 │
│    │                                                             │
│    └── Unblock dependent issues (ai-blocked → ai-task)          │
│                                                                  │
│  agents.py — AGENT_REGISTRY + PIPELINE_STAGES definitions       │
│  tools.py  — BaseTool subclasses (GitHub, Shell, File)          │
└─────────────────────────────────────────────────────────────────┘
```

---

## Component Breakdown

### 1. Webhook Server (`webhook/server.js`)

**Responsibilities:**
- Receive and verify GitHub webhook events (HMAC SHA-256 signature)
- Filter to tracked labels: `ai-task`, `ai-design`, `ai-frontend`, `ai-backend`, `ai-integration`, `ai-qa`, `ai-review`
- Skip issues labeled `ai-blocked` or `ai-in-progress`
- Maintain an in-memory job queue with configurable concurrency (`MAX_CONCURRENT`, default 1)
- Spawn `python3 crew/pipeline.py` as a child process, streaming stdout to console
- Recover from failures: post error comment, re-label as `ai-task`
- Expose `GET /health` with queue/running/history status

**State:**
- In-memory only — queue does not survive server restart
- Queue: array of pending jobs
- Running: set of active spawn handles
- History: recent job results (last N)

**Design choice — in-memory queue:**
A persistent queue (Redis, DB) was intentionally avoided for MVP. A single server handles one concurrent job by default; if the server restarts, in-flight jobs are lost but can be retried by re-labeling the issue.

---

### 2. AI Pipeline (`crew/pipeline.py`)

**Responsibilities:**
- Parse CLI args: `--issue`, `--repo`, `--label`, `--repo-path`
- Read issue title/body via `gh issue view --json`
- Select pipeline type based on label:
  - `ai-design` → full 5-stage pipeline
  - `ai-task` → single fullstack agent + QA + Review (3 stages)
  - `ai-frontend`, `ai-backend`, etc. → direct single-stage
- Create or check out branch `ai/issue-{N}`
- Run pipeline stages; parallel stages via `ThreadPoolExecutor`
- After each stage: `git add -A`, commit with stage info, push
- After all stages: open PR with "Closes #{N}" in body
- Update `CLAUDE.md` decisions log after each agent
- Scan `ai-blocked` issues after completion; unblock resolved dependencies
- Exit 1 on failure with GitHub comment

**Idempotency:** The pipeline checks whether branch `ai/issue-{N}` exists before creating it, allowing safe re-runs.

---

### 3. Agent Registry (`crew/agents.py`)

**Agent definitions:**

| Agent | Label trigger | Timeout | Responsibility |
|-------|--------------|---------|----------------|
| Designer | `ai-design` (Stage 1) | 10 min | Design spec: components, API contract, data flow, test scenarios |
| Frontend | Parallel Stage 2 | 15 min | Build UI components with mock data matching API contract |
| Backend | Parallel Stage 2 | 15 min | Build API endpoints per contract, Zod validation, service layer |
| Integration | Stage 3 | 15 min | Replace mocks with real API calls, wire error/loading states |
| QA | Stage 4 | 15 min | Test, find bugs, fix them, write missing tests, post QA report |
| Reviewer | Stage 5 | 10 min | Validate against CLAUDE.md conventions, fix minor issues, open PR |
| Fullstack | `ai-task` | 20 min | Full feature in one shot (used for smaller tasks) |

**Registry structure:**
```python
AGENT_REGISTRY: dict[str, Callable] = {
    "ai-design": designer_agent,
    "ai-task": fullstack_agent,
    # ...
}

PIPELINE_STAGES: dict[str, list] = {
    "multi": [[designer], [frontend, backend], [integration], [qa], [reviewer]],
    "single": [[fullstack], [qa], [reviewer]],
    "direct": [[<direct_agent>]],
}
```

**Memory:** All agents use CrewAI memory (`memory=True`) with `LongTermMemory`, `ShortTermMemory`, and `EntityMemory` for context persistence across stages.

---

### 4. Shared Tools (`crew/tools.py`)

| Tool | Description |
|------|-------------|
| `GitHubIssueTool` | Reads issue JSON via `gh issue view --json` |
| `GitHubCommentTool` | Posts comment via `gh issue comment` |
| `GitHubLabelTool` | Add/remove labels via `gh issue edit` |
| `ShellTool` | Runs shell commands (5 min timeout, blocks dangerous patterns) |
| `FileReadTool` | Reads file, truncates at 15,000 chars |
| `FileWriteTool` | Writes file, creates parent dirs |

**Security:** `ShellTool` blocks `rm -rf /`, `sudo rm`, and other dangerous patterns via an allowlist/denylist approach.

---

### 5. Issue Creation Script (`scripts/create-issues.sh`)

Converts a `PLAN.md` into GitHub issues with:
- `## Heading` → issue title
- `[depends: #N, #M]` → dependency tracking + `ai-blocked` label
- Keyword detection → appropriate label (`design`, `frontend`, `backend`, etc.)
- Structured issue body (Objective, Scope, Dependencies, Acceptance Criteria)
- Prints local→GitHub issue number mapping

---

## Data Flow

### Full Pipeline Run (ai-design label)

```
GitHub Issue #42 (label: ai-design)
  → POST /webhook (GitHub → server)
  → HMAC verification ✓
  → Not ai-blocked, not ai-in-progress ✓
  → Enqueue job { issue: 42, label: "ai-design", repo: "...", repoPath: "..." }
  → Dequeue when slot available
  → POST /issues/42/comments "🤖 Starting design stage..."
  → spawn python3 pipeline.py --issue 42 --repo owner/repo --label ai-design --repo-path /path
      → gh issue view 42 --json title,body
      → get_pipeline_for_label("ai-design") → ("multi", 5 stages)
      → git checkout -b ai/issue-42
      → Stage 1: Designer Agent
          → read CLAUDE.md
          → generate docs/design-spec-42.md (components, API contract, test scenarios)
          → git add -A && git commit && git push
          → gh issue comment 42 "✅ Design spec complete: docs/design-spec-42.md"
      → Stage 2 (parallel):
          Frontend Agent reads design-spec-42.md → builds UI with mock data
          Backend Agent reads design-spec-42.md → builds API endpoints
          → git add -A && git commit && git push (each)
      → Stage 3: Integration Agent
          → replaces mocks with real API calls
          → git add -A && git commit && git push
      → Stage 4: QA Agent
          → runs tests, fixes bugs, writes missing tests
          → git add -A && git commit && git push
      → Stage 5: Reviewer Agent
          → validates against CLAUDE.md, fixes minor issues
          → git add -A && git commit && git push
          → gh pr create --title "feat: ..." --body "Closes #42"
      → scan ai-blocked issues, unblock resolved deps
  → Remove ai-in-progress label
  → Job complete → log to history
```

---

## AI Integration Points

```
┌─────────────┐
│ CLAUDE.md   │  ◄── read by every agent before working
└─────────────┘

┌─────────────────────────────┐
│ design-spec-{N}.md          │  ◄── contract between Stage 1 and Stage 2
│  - Component breakdown      │
│  - API contract             │      Frontend uses: API contract shapes → mock data
│  - Data flow                │      Backend uses:  API contract → implementation
│  - Test scenarios           │
└─────────────────────────────┘

┌─────────────────────────────┐
│ Anthropic Claude Opus API   │  ◄── used by all CrewAI agents
│  ANTHROPIC_API_KEY env var  │
└─────────────────────────────┘
```

---

## Storage

| Data | Storage | Lifetime |
|------|---------|---------|
| Webhook job queue | In-memory | Server restart |
| Job history | In-memory (last N) | Server restart |
| Design specs | Git repo (`docs/`) | Permanent |
| Agent memory | CrewAI local storage | Persistent |
| Pipeline output | Git repo (commits) | Permanent |

**No database required** for MVP. All persistent state lives in the git repository.

---

## Failure Modes & Recovery

| Failure | Detection | Recovery |
|---------|-----------|---------|
| Webhook signature invalid | HMAC check | Return 401, ignore event |
| Issue is ai-blocked | Label check | Skip, do not enqueue |
| Pipeline process exits with code 1 | Node `close` event | Post error comment, re-label `ai-task` |
| Agent timeout | CrewAI `max_execution_time` | Agent raises, pipeline catches, continues or exits |
| Git push fails | `subprocess` non-zero exit | Retry once, then fail pipeline |
| gh CLI not authenticated | Non-zero exit from gh command | Fail fast with descriptive error |

---

## Scalability Notes (MVP → V2)

The current in-memory queue and single-process design intentionally limits to `MAX_CONCURRENT=1`. For teams needing higher throughput:

- Replace in-memory queue with Redis/BullMQ
- Run multiple webhook server instances behind a load balancer
- Use Anthropic Batch API for non-time-sensitive stages
- Add a PostgreSQL store for job history and audit trail
