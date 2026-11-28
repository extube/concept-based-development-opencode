# Concept-Based Development — OpenCode multi-agent harness

A generic, project-independent harness for building software with a team of
AI agents in [OpenCode](https://opencode.ai). It encodes one core idea:

> **Design the product first, as a written, user-approved Concept — then let
> a managed pipeline of specialized agents turn it into working, merged code
> without ever needing to talk to the user.**

All agent interaction rules are defined in [AGENTS.md](AGENTS.md) and
mechanically enforced by the permission system in
[.opencode/opencode.jsonc](.opencode/opencode.jsonc). This repository
contains **only the harness** — drop your product into it, or start a new
project from it.

---

## The approach

Traditional "vibe coding" with agents fails in one of two ways: either every
small decision interrupts the user (the agent asks, the human becomes the
bottleneck), or nothing interrupts the user and the agent builds the wrong
product confidently. Concept-based development resolves this by moving all
product understanding **into documents, before any code**, and by giving
agents two narrow, well-defined channels to the human.

### The pipeline

```
user ──▶ 1. CONCEPT (interactive)      concept/ graph           ← each concept approved by the user
              │
              ▼
         2. ARCHITECTURE (autonomous)  docs/ARCHITECTURE.md + repo scaffold
              │
              ▼
         3. DESIGN (autonomous)        docs/DESIGN.md           ← approved by the user
              │
              ▼
         4. TECHNICAL TASK (autonomous) docs/TZ.md              ← approved by the user
              │
              ▼
         5. BUILD LOOP (per feature)   feat/sub/bug branches ──▶ squash-landed into dev
                                       (one pre-merge CI gate; per-feature user approval
                                        by default, or fully autonomous via
                                        NOT_MAINTAIN_APPROVAL=true)
```

Each phase has a single deliverable document. Downstream agents never talk
to the user — they read the documents. The documents are complete and
self-contained by construction: the concept interview produces concepts a
stranger could implement; the DESIGN is written so "an agent with no access
to the designer can implement a page from its section alone".

### The concept graph (`concept/`)

Product decisions are not one document but a graph of **atomic, immutable
concept files** (`concept/Concept-<hash>.md`), plus the root
`concept/Genesis.md` (title only — the anchor of last resort). Each concept
carries `title`, `description`, an author sign (`author` + `approved` — the
user's in-chat approval IS the signature) and **anchors**: `supplement:`
when it coexists with an older concept (purple buttons + green text), or
`cancel:` when it replaces a contradictory one (all buttons green → all
buttons red). A concept is **in force** unless cancelled by an in-force
concept. The concept agent chooses anchors automatically, links each target
with its title (`scripts/concept.sh link`), and lands one concept per
approval on its own `concept/<number>-<title>` branch — a hook
(`.githooks/post-commit`) enforces immutability, one-file landings and the
whole rule set. See AGENTS.md "Concept objects".

### The five interview topics (Phase 1, the `concept/` graph)

1. **Product** — what it is, target users, jobs-to-be-done, integration
   surface (API contract, if any).
2. **Aims & restrictions** — scope, platforms, accessibility,
   localization, explicit non-goals.
3. **Common values** — the ONE development priority the whole team
   optimizes for (performance / security / detail-rich / aesthetics / a
   weighted mix).
4. **Visual language** — concrete palette (hex), typography mood,
   spacing/density, themes.
5. **Delivery strategy** — SSR / SPA / progressive enhancement / PWA /
   native-wrapper path, chosen explicitly **for v1**, with the signals that
   would trigger a change later.

### Two channels to the human — and only two

| Channel | Scope | Why |
| --- | --- | --- |
| **concept** (primary) | product & working stream: approvals, reviews, build-loop decisions | product decisions need a human |
| **devops** (primary) | environment & system rules: configs, grants, tooling, processes | environment changes need a human |

Everything else is **no-ask**: sub-agents never interrupt the user. Blocked
by a missing permission? Try a workaround → need advice? mark the report
"ADVICE NEEDED" (the process manager consults the architect in think mode)
→ truly impossible? **self-block the task card** with `--reason` and stop
cleanly. The grant is escalated up the chain (process → concept → user →
devops), applied, and the card is reopened + the agent's session resumed
where it stopped.

### Roles

| Role | Mode | Job |
| --- | --- | --- |
| **concept** | primary | concept interview, pipeline coordination, the user's product channel |
| **devops** | primary | owns ALL environment settings (`AGENTS.md`, `.opencode/**`, `Makefile`, `scripts/**`, task-DB schema); the user's environment channel |
| **root** | primary | full-access universal agent for anything; keeps only the `git push main` consent gate |
| **process** | subagent | the pipeline manager: turns DESIGN+TZ into task cards, spawns/resumes architect, design and worker instances, runs the ONE pre-merge CI round, squash-lands features into `dev` |
| **architect** | subagent | stack choice, `ARCHITECTURE.md`, repo scaffold, `TZ.md`; also gives consultations in think mode |
| **design** | subagent | `DESIGN.md` (sitemap, per-page UX, acceptance criteria); feature-scoped design passes; read-only on code |
| **worker** | subagent | implements exactly ONE feature on its own `sub/` branch; hands over `ready-for-merge` |
| **tester** | disabled | retired — QA is CI |

**Concept → process is the only spawning edge out of the concept agent:**
the process agent spawns every other instance itself.

### QA is CI — once, pre-merge

There is no tester agent and no "final sweep" verification agent (those burn
quota and re-do what CI proves). Per feature:

```
worker done ──▶ ready-for-merge ──▶ [user approval (default)] ──▶ squash sub/bug → feat
              ──▶ make lint && make test && make build  (the ONE CI round, on feat)
                    ├── green ─▶ squash feat → dev, task auto-closes, branches deleted
                    └── red ───▶ NOTHING merged; CI log saved, bug filed,
                                 task reopened on bug/<hash>-<slug>, same worker resumes
```

### Git flow in one paragraph

`main` is published (pushes approval-gated, never merged into). All work
happens under `dev`: one task = one branch hierarchy
`feat/<hash>-<slug>` (process, from `dev`) → `sub/<hash>-<slug>` /
`bug/<hash>-<slug>` (worker, from the feat branch). Every landing is
**squash-only** (`git merge --squash` + ONE commit); merge commits into
`dev` are unwound by [`.githooks/post-merge`](.githooks/post-merge).
Branch hierarchies are deleted after landing. The `<hash>` is a unique
8-hex id per sub-agent instance — it ties together the instance's branches,
task rows, session record and log file, so its whole history is traceable.

### Audit trail

- **`tasks.db`** (SQLite, WAL) — task cards, every transition, MR records,
  bugs. Runtime state, not committed. The only interface is
  `scripts/task.py`; the lifecycle and per-transition authority are enforced
  in code — an actor cannot set a status it does not own.
- **`docs/sessions/<hash>.md`** — one record per sub-agent instance
  (role, parent, OpenCode session id, status, report). **Committed** — the
  durable record of who did what.
- **`docs/logs/<hash>.log`** — work logs (gitignored, local runtime trail).
- **`data/logs/activity.log`** — the `activity-log` plugin appends one line
  per tool call and session lifecycle event.

### Token-budget discipline

The full Concept/ARCHITECTURE/DESIGN/TZ texts are **never auto-injected**.
Only the compact reading map ([docs/DOCS-INDEX.md](docs/DOCS-INDEX.md))
enters every session; each agent reads exactly the sections its task card
references. Workers are bounded by a steps cap (`steps: 200`) plus
OpenCode's automatic compaction, and commit incrementally so a run's end
can never wipe completed work.

---

## Repository layout

```
.opencode/
  opencode.jsonc            # global permission rules (git guards, identity lock,
                            #   spawn scoping, subagent depth)
  agents/*.md               # role definitions: concept, devops, root, process,
                            #   architect, design, worker, tester (disabled)
  plugins/activity-log/     # per-tool-call activity log plugin
.githooks/post-merge        # unwinds illegal merge commits into dev
  .githooks/post-commit      # concept-object guard for dev (immutability,
                             #   one-file landings, anchors, numbering)
scripts/
  task.py                   # task-DB interface (lifecycle + authority enforced)
  concept.sh                # concept-graph helper: next/list/check/link/status
  open-feature.sh           # ONE command: worker hash + feat branch + task card
  session.sh                # session records (new/set/close/list)
  log.sh                    # per-instance work logs
  test-task.sh              # test suite for the DB interface + opener
docs/
  DOCS-INDEX.md             # the only auto-injected doc (reading map)
  ../concept/               # ← the concept graph: Genesis.md + Concept-<hash>.md
                             #    (one atomic decision per file, immutable)
  ARCHITECTURE.md           # ← architect pass 1
  DESIGN.md                 # ← design pass
  TZ.md                     # ← architect pass 2 (feature/task split)
  sessions/  bugs/  logs/  refs/
Makefile                    # coordination wrappers + product placeholders
AGENTS.md                   # the full rules of agent interaction
```

## Getting started

1. Copy this folder as your new project root (or copy the harness files into
   an empty repo) and `git init` if needed.
2. `make hooks` — activate the git hooks (squash-only + concept guards).
3. Set your commit identity: copy `.env.example` to `.env`, fill it in, and
   configure the repo-local git `user.name` / `user.email` from it.
4. Pick a model in `.opencode/opencode.jsonc` (the `"model"` key).
5. Open OpenCode in the TUI, select the **concept** primary agent, and start
   the Phase-1 interview. From that point the pipeline runs itself, surfacing
   only the per-concept approvals (each concept is one approval), the
   DESIGN/TZ approvals, and the per-feature merge approvals (unless
   `NOT_MAINTAIN_APPROVAL=true`).

## Tuning

- **Autonomous builds:** set `NOT_MAINTAIN_APPROVAL=true` in the
  environment to remove the per-feature merge gate (the pre-merge CI round
  still gates every landing).
- **New role or permission change:** ask the **devops** agent — it owns all
  environment files. No other agent (and no human editing behind its back)
  should touch them.
- **Worker capacity:** tune `steps` in `.opencode/agents/worker.md`.

## Provenance

This harness is the generic extraction of a working system that delivered a
real multi-agent product front-end (30+ features, two delivery waves) with
the full concept → architecture → design → TZ → build-loop pipeline, hash
traceability, and QA-as-CI. Project specifics were removed; the rules of
agent interaction are kept as-is.
