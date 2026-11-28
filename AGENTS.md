# AGENTS.md

Rules for AI agents and contributors working in this repository.

## Communication & escalation policy

**The no-ask rule:** with the two exceptions below, no agent ever asks the
user anything. The user is reached only through the two primary agents.

1. **Two agents may talk to the user**, each in its own scope:
   - the **concept agent** — project/product working-stream decisions only:
     concept approval, DESIGN/TZ review, per-feature gates, and escalations
     of grants or decisions it cannot make itself;
   - the **devops agent** — environment, system rules, and processes: the
     user interacts with devops **directly** to change system rules,
     processes, and environment settings. Devops is exempt from the no-ask
     rule for that scope only.
2. **Every other agent must never ask the user anything in chat.** If an
   agent lacks a permission for something, it first tries to solve the task
   without that permission (workaround within its allowed tools and files).
   Permission prompts ("ask" effects) must never be triggered by sub-agents.
3. **Advice requests** go to the architect, routed through the agent's
   process manager: worker, feature-scoped design, architect and design
   instances all route via the **process** (their process manager), which
   reports to the **concept agent** when the user must decide.
   Architect consultations run in **think mode** — read, analyze,
   answer only: no file edits, no git writes, no spawns; the answer is
   delivered in the consult instance's report. Advice requests are logged
   via `scripts/log.sh` and marked **"ADVICE NEEDED"** in the agent's
   report.
4. **Self-block on impossibility:** if a task is impossible with the current
   permissions, the agent blocks its own card, closes its session record as
   `blocked`, and stops cleanly:
   ```bash
   python3 scripts/task.py status <id> blocked --as <hash> --reason "<missing>"
   ```
5. **QA is CI, run by the process:** there is no QA step by a tester
   subagent — the process runs **exactly one** CI gate per feature
   (`make lint && make test && make build` on the feature's
   `feat/<hash>-<slug>` branch, at the last moment before landing it into
   `dev`). Green → the feat branch is squash-landed into `dev` and the task
   auto-closes; red → the process saves the CI output to
   `docs/bugs/ci-<slug>-N.log`, files the bug itself, and reopens the task
   for the same worker on a `bug/<hash>-<slug>` branch (from the feat
   branch). There is **no post-merge CI on `dev`** and **no final-sweep /
   verification-check agent at feature finish** — the one CI round is the
   only gate. The tester role is disabled in its config
   (`disabled: true` in `.opencode/agents/tester.md`); `assign-tester` and
   the `tester_hash` column are deprecated/unused.
6. **Grants — devops only, at the user's direction:** no agent edits
   environment settings to grant itself or anyone else permissions. Only the
   **devops agent** changes environment settings (`.opencode/**` agent
   configs, `opencode.jsonc`, plugins, plus `AGENTS.md`, `Makefile`,
   `scripts/**`, and the task DB schema), always at the user's direction.
   Process managers escalate instead of granting:
   - the **process** is the process manager of architect, design, worker
     and feature-scoped design instances — it leaves a blocked-permission
     card `blocked` and reports the exact missing grant to the
     **concept agent**;
   - the **concept agent** is the process manager of its **process**
     instance — likewise, it informs the user, who directs **devops** to
     make the grant.
   After devops has granted, the process manager sets the card back to
   `in-progress` (`blocked → in-progress`) and resumes the instance's stored
   OpenCode session (the `opencode-session` field in
   `docs/sessions/<hash>.md`) so it continues where it stopped. If the change
   needs something devops cannot do at the user's direction, the card stays
   `blocked` and the concept agent brings it to the user.

## Git Flow Rules

The workflow is based on a `dev` branch with feature and bugfix branches.

### Branches

| Rule | Detail |
| --- | --- |
| Pushing `main` | Only with the user's explicit direction — mechanically gated: `git push * main` / `git push * main:*` trigger an interactive approval prompt; an approval is the user's consent. |
| Don't merge into `main` | Never merge any branch into `main`. |
| Don't commit to `dev` | Never commit directly on the `dev` branch. |
| Pushing `dev` and feat/sub/bug branches | Allowed to the project remote at the user's direction. |
| Merging into `dev` is allowed | You may land `feat/*` branches into `dev` — **squash-only**: `git merge --squash <branch>` + a single commit; merge commits into `dev` are unwound by `.githooks/post-merge` (exception: syncing from `main`). Sub/bug work is squash-landed into its `feat/*` branch first. |

### Local clones

- After cloning on a workstation, if git reports *"detected dubious
  ownership in repository at …"* (the clone directory is owned by a
  different user than the one running git), add an exception:
  `git config --global --add safe.directory /path/to/clone`.
  This is a per-machine git setting; it is not part of the repository.

### Primary agents — user-selected in the TUI

- The user selects the primary agents in the OpenCode TUI; no agent spawns
  them:
  - **root** — universal full-access agent: can do anything, never asks for
    permission, may offer the owner options when a decision is genuinely
    theirs; the only gate it keeps is the approval prompt on pushing `main`
    (that prompt IS the owner's consent);
  - **concept** — when the user wants to change or drive the **product**
    (concept, reviews, approvals, build-loop decisions);
  - **devops** — when the user wants to change the **environment** (system
    rules, processes, configs, tooling).
- Spawning `concept` or `devops` as subagents is mechanically denied
  (global `subagent` deny rules in `.opencode/opencode.jsonc`; both are
  also `mode: primary` and therefore not spawnable anyway).

### Spawn & edit scope (mechanically enforced)

| Agent | May spawn | May edit |
| --- | --- | --- |
| **root** | any subagent | anything |
| **concept** | **only `process`** | **only `concept/**` — new concept files on its own `concept/<number>-<title>` branches; landed concepts are immutable (hook-enforced) |
| **devops** | **nothing** (`subagent *` deny) | its owned environment files |
| **process** | **architect, design, worker** — by its main task | `docs/**` only |
| **architect / design / worker** | nothing | per their task scope |

- **Concept → process is the only edge:** concept routes requests and user
  approvals to the process agent; the process agent spawns every other
  instance itself (architect, design, worker, feature-scoped design,
  architect consult instances). Concept never spawns architect, design or
  worker directly.
- **Devops spawns nothing:** it is the environment owner; all its work is
  done by direct edits and shell, never via subagents.

### Commit identity

- `.env` (gitignored, canonical source) holds the project identity:
  `GITHUB_USERNAME`, `GITHUB_EMAIL` (see `.env.example`).
- **All commits — by humans and every agent — are created only with this
  identity.** It is enforced by the repo-local git config
  (`user.name` / `user.email` from `.env`), which every commit in this
  checkout picks up automatically.
- **No agent may override the commit identity.** Denied mechanically (see
  `.opencode/opencode.jsonc`): `git config user.*` / `--global` / `--local` /
  `--add` / `--replace`, `git commit --author=…`, `git -c …user…` /
  `…author…` / `…committer…`, and the `GIT_AUTHOR_*` / `GIT_COMMITTER_*` /
  `GIT_CONFIG_*` environment-variable prefixes.
- If the identity ever needs to change, the user directs the **devops
  agent**, which updates `.env` and the repo-local git config.

### Remotes & publishing

- The project remote is `origin` (added at the user's explicit direction).
- `main` is the published branch. Pushes to `main` happen only when the
  user explicitly asks, enforced by the approval prompt on the push command.
- `main` already exists with the correct name; never run
  `git branch -M main`-style renames while other branches exist.

### Branch naming (hash-based)

Every spawned sub-agent instance receives a **unique instance hash** `<hash>`:
**8 lowercase hex characters** (e.g. `1640ba9e`, generated with
`od -An -N4 -tx1 /dev/urandom | tr -d ' \n'`). One sub-agent instance = one
feature = one hash.

Branch names **must** follow this hierarchy:

```
feat/<hash>-<description>        ← the process, from dev
sub/<hash>-<description>         ← the worker, from the feat branch
bug/<hash>-<description>         ← the worker, from the feat branch (fix rounds)
concept/<number>-<title>         ← the concept agent, from dev (one concept per branch)
```

Examples:

```
feat/1640ba9e-task-table-component          (process creates, from dev)
sub/1640ba9e-task-table-component           (worker's work branch, from feat)
bug/1640ba9e-fix-task-row-re-render         (fix round, from feat)
```

Where:

- `<hash>` — the 8-hex instance hash of the **feature worker** that owns the task;
- `feat/<hash>-...` — the feature's integration branch, created by the
  **process** from `dev`; the process lands the worker's sub/bug branches
  into it and runs the single pre-merge CI round on it;
- `sub/<hash>-...` — the worker's work branch, created by the **worker**
  FROM the feat branch (never from `dev`);
- `bug/<hash>-...` — a fix branch **reuses the hash of the feature sub-agent**
  the bug belongs to, so all work on one feature (including its bugs) is
  attributable to a single instance; also branched from the feat branch;
- `<description>` — a short, lowercase, hyphen-separated description.

**Branch cleanup on landing:** when a `feat/*` branch is squash-landed into
`dev`, the process deletes it **and every `sub/*` and `bug/*` branch created
from it** — the hierarchy lives only while the feature is in flight.

### Core rules

1. **Pushes to `main` only at the user's explicit direction** (approval-prompt
   gated, see Branches). Pushing `dev` and feat/sub/bug branches is allowed at
   the user's direction.
2. **Never merge into `main`.**
3. **Never commit directly on `dev`.** All work happens on
   `sub/<hash>-*` / `bug/<hash>-*` branches under a `feat/<hash>-*` branch,
   landed into `dev` by squash-merging the feat branch.
4. **Squash-only landings.** Every landing into `dev` — and every landing of
   sub/bug work into its feat branch — is `git merge --squash <branch>` +
   ONE commit; merge commits into `dev` are unwound by
   `.githooks/post-merge` (exception: syncing from `main`).
5. **One sub-agent instance = one feature = one hash:** the instance works on
   exactly **one feature hierarchy** (`feat/<hash>-<slug>` with its own
   `sub/<hash>-*` work branches), but may complete **any number of bug-fix
   rounds** on `bug/<hash>-<slug>` branches (each branched from the feat
   branch) — all attributable to the same instance. The hash is used for its
   branch names, its task-DB records, its session record and its log file,
   so the whole history of an instance is traceable.

### Git rights matrix (mechanically enforced by `.opencode` permissions)

| Agent | Git rights |
| --- | --- |
| **concept (primary)** | Owns the concept graph: creates/lands/deletes its own `concept/<number>-<title>` branches — each lands into `dev` squash-only as ONE added `concept/Concept-<hash>.md` (or `concept/Genesis.md`, first concept only) with nothing else changed or removed, subject `merge: squash concept/<number>-<slug>`; read-only git inspection elsewhere. `.githooks/post-commit` unwinds any violating landing. |
| **worker** | Read + commit on its own `sub/<hash>-*` / `bug/<hash>-*` branches only (`status/add/commit/log/diff/show/checkout`); may create ONLY those branches, and only from its feat branch; **denied**: deleting/renaming branches, branching from `dev`, `git branch *`, merges, push, commits on `dev` or on the feat branch. The process creates the feat branch; the worker branches and commits on sub/bug. |
| **process** | Branch management + squash landing: `git checkout dev`, `git checkout feat/*`, `git merge --squash feat/sub/bug/*`, plus the **single landing commit immediately after each squash merge** (`git add -A && git commit -m "merge: squash <branch>"` — on the feat branch when landing sub/bug work, on `dev` when landing the feat branch), create/delete `feat/*`, `sub/*` and `bug/*` branches; read-only git inspection (`git status/log/diff/show *`). **No other commits** — commits on feat/sub/bug branches belong to the worker; non-squash merges are denied (config) and unwound by `.githooks/post-merge`. Compound shell commands are checked per subcommand: never pipe/chain into binaries outside the allowlist (`head`, `tail`, `grep`, …) — that denies the whole command. |
| **tester** | Disabled (role retired; QA is the single pre-merge CI run by the process). |
| **design** | Read-only on code, never touches git (feature-scoped design instances included). |

### Automation tied to branches

- **Auto task creation on feature opening:** `scripts/open-feature.sh <slug>
  [depends] --as <processHash>` is the ONE feature-opening command — it
  generates the worker hash + session record, creates
  `feat/<hash>-<slug>` from `dev` (no checkout) and auto-creates the task
  card (`todo`) linked to hash + branch; the process fills the acceptance
  criteria right after (`task.py criteria <id> "<text>" --as <processHash>`).
- **Concept-object guard:** `.githooks/post-commit` checks every `dev`
  commit that touches `concept/` — immutability (landed concepts can never
  be changed or deleted), one-file landings, the landing subject and unused
  numbers, and file content (title/description/author/approved/anchors;
  Genesis = title only, first concept ever, never cancelled; anchors must
  resolve to landed concepts). Violations are unwound automatically — see
  "Concept objects" below.
- **One CI round, pre-merge:** the process runs
  `make lint && make test && make build` exactly once per feature — on the
  `feat/<hash>-<slug>` branch, at the last moment before landing it into
  `dev`. Green → the feat branch is squash-landed into `dev`, the task
  auto-closes (`task.py ci <id> green` sets `merged → done`) and the whole
  branch hierarchy is deleted. Red → nothing is merged; the MR record is
  marked `failed` and the flow routes through the bug fix path on a
  `bug/<hash>-<slug>` branch.

---

## Concept objects (`concept/`)

The project's product decisions live as **atomic, immutable concept files**
in `concept/` — one idea / one rule per file — instead of a single
monolithic document. The concept agent owns this graph; every other agent
reads it and none may edit it.

### The files

- `concept/Genesis.md` — the ROOT, landed exactly once: title only (no
  description, no anchors, no body). It decides nothing about the product;
  it exists so a concept that supplements or cancels nothing still has an
  anchor target. Genesis cannot be cancelled.
- `concept/Concept-<hash>.md` — every other concept; `<hash>` is a fresh
  8-lowercase-hex id. Front matter: `title`, `description`, `author` +
  `approved` (the author sign — the user's explicit approval of the text in
  chat IS the signature), and one or more `anchors`
  (`- supplement:<target>` / `- cancel:<target>`; target = another
  concept's hash, or `genesis`). The body carries the auto-generated
  `## Anchors` section (`scripts/concept.sh link <file>` — never
  hand-typed) linking each target with its title, so the author can explore
  the graph without extra tools.

### Anchors and validity

- `supplement:` — the new concept does **not** conflict with the target;
  both stay in force together (old: "the site has purple buttons" + new:
  "the site has green text" — text color does not conflict with buttons).
- `cancel:` — the new concept contradicts the target on the same aspect and
  replaces it; the target leaves force (old: "all of the site's buttons
  must be green" → new: "all of the site's buttons must be red" — a site
  cannot have both).
- **In force** = not cancelled by any in-force concept.
  `scripts/concept.sh list` prints the graph with statuses
  (root / in-force / cancelled); downstream agents follow in-force concepts
  only. Cancelled concepts remain in the graph, immutable, but bind nobody.
- **Choosing anchors is the concept agent's automatic job** — it scans the
  graph, prefers in-force concepts over Genesis (Genesis is the last
  resort), may use several anchors; the author approves the concept as a
  whole and may explore the anchors at will.
- Conflict-vs-orthogonal is an authored decision, not mechanically
  detectable: two in-force concepts that contradict each other without an
  explicit cancel are a known gap. A future conflict-resolver system will
  detect them; until then the concept agent resolves them with the user by
  writing the cancelling concept.

### Immutability & landings (hook-enforced, `.githooks/post-commit`)

Every commit on `dev` that touches `concept/` must be a concept landing:
exactly ONE added file — `concept/Genesis.md` (only as the first concept
ever) or `concept/Concept-<8hex>.md` — with nothing changed or removed,
subject `merge: squash concept/<number>-<slug>` with a never-before-used
number (dev's history is the number ledger), and valid content/anchors.
Any violation — including modifying or deleting a landed concept — is
unwound automatically. Corrections happen only through NEW supplementing or
cancelling concepts. Branches `concept/<number>-<title>` are created from
`dev` by the concept agent and deleted after landing; numbers come from
`scripts/concept.sh next`. Test suite: `make test-concept`.

## Task / Session / Log system

The repository carries a lightweight coordination system so sub-agents can
work without stepping on each other.

### Instance hashes

- Each sub-agent instance generates one hash at start:
  `od -An -N4 -tx1 /dev/urandom | tr -d ' \n'` (8 lowercase hex chars).
  Feature workers get theirs from `scripts/open-feature.sh` automatically.
- The hash identifies the instance everywhere: branch names, task records
  (`worker_hash` / `created_by`), session file `docs/sessions/<hash>.md`,
  log file `docs/logs/<hash>.log`.
- Bug-fix rounds continue on `bug/<hash>-<slug>` branches carrying the
  **feature worker's** hash, branched from the feature's `feat/<hash>-*`
  branch; the process creates those branches and resumes the same worker
  session to fix.

### Task database (`tasks.db`)

`tasks.db` is a SQLite database (WAL mode) at the repo root. It is **runtime
state and not committed** (see `.gitignore`); the durable audit trail lives in
its `task_log` table and in session files (`docs/logs/` is gitignored and
stays local).

The **only** interface is `scripts/task.py`. Never touch the DB directly.

Schema:

- `tasks` — `id, hash, title, branch, tz_section, criteria, test_cases,
  constraints, status, created_by, worker_hash, tester_hash (kept, unused),
  depends_on, bug_branches, created_at, updated_at`. `branch` tracks the
  task's **current work branch** (the `feat/<hash>-<slug>` branch, or the
  latest `bug/<hash>-<slug>` fix branch after a CI-failure reopen).
  `test_cases` — the concrete test suites/cases the task must keep green
  and extend (process fills right after `criteria`, same authority);
  `constraints` — hard "do not touch / do not add" limits for the worker
  (e.g. no new dependencies, reconcile names only). Both are set via
  `task.py tests|constraints <id> "<text>" --as <processHash>` and are part
  of the card the worker reads.
- `task_log` — `task_id, actor, action, detail, at` (every mutation)
- `merges` — MR records, one per ready-for-merge round: `id, task_id,
  branch, status (open | merged | failed), opened_at, merged_at, ci_result,
  ci_log`. The `in-progress → ready-for-merge` transition **auto-opens** the
  MR record (the worker does one action only); `ready-for-merge → merged`
  stamps `merged_at`; the `ci` command records `ci_result`/`ci_log`.
- `bugs` — `task_id, hash, slug, file (the CI-log context file), severity,
  status, created_at`

#### QA is CI (no tester)

QA is the single CI gate run by the **process** — once per feature, on the
`feat/<hash>-<slug>` branch, at the LAST moment before it is landed into
`dev`: `make lint && make test && make build`. Green → the feat branch is
squash-landed into `dev` and the task auto-closes (`merged → done`); red →
nothing is merged — the process saves the full CI output to
`docs/bugs/ci-<slug>-N.log`, records the red run, files the bug with that
context file, and reopens the task for the same worker on a
`bug/<hash>-<slug>` branch (branched from the feat branch). There is **no
post-merge CI on `dev`**, and there is **no final-sweep /
verification-check agent** — the one CI round is the only gate. The tester
role is disabled; `assign-tester` is deprecated and `tester_hash` is kept
as an unused column.

#### Task lifecycle and authority

| From | To | Allowed for |
| --- | --- | --- |
| (new) | todo | process (`created_by`) — via `task.py new` / `open-feature.sh` |
| todo → in-progress | worker (`worker_hash`) |
| in-progress → ready-for-merge | worker (`worker_hash`) — auto-opens the MR record |
| in-progress → blocked | worker (`worker_hash`, `--reason` required) |
| ready-for-merge → in-progress | process (`created_by`) — after a red pre-merge CI run, **only after the bug is filed** (enforced) |
| ready-for-merge → merged | process (`created_by`) — **this transition IS the merge moment**: the feat branch lands into `dev` after the pre-merge CI is green (concept approves the landing in default mode) |
| merged → done | process (`created_by`) — **automatic when the pre-merge CI was green** (`task.py ci <id> green`, recorded after the landing) |
| merged → in-progress | process (`created_by`) — legacy path, after the bug is filed (enforced) |
| blocked → in-progress | process (`created_by`) |

Every other transition is rejected with a clear error, and each transition is
only allowed for the actor recorded on the task (process = `created_by`,
worker = `worker_hash`). Acceptance criteria text lives in the `criteria`
column — **the DB is the single source of truth for task state.**

#### CLI examples

```bash
# Process opens a feature — ONE command: worker hash + session record,
# branch feat/<hash>-<slug> from dev (no checkout), task card (todo):
scripts/open-feature.sh task-table-component - --as ab12cd34
# → hash: <hash>, task: <id>, branch: feat/<hash>-task-table-component

# Process fills the acceptance criteria right after:
python3 scripts/task.py criteria <id> "criterion one; criterion two" --as ab12cd34
# …and the test cases + constraints (same authority):
python3 scripts/task.py tests <id> "suites/cases to keep green and extend" --as ab12cd34
python3 scripts/task.py constraints <id> "do-not-touch / do-not-add limits" --as ab12cd34

# Worker starts (branches sub/<hash>-<slug> from the feat branch itself) /
# hands over for merge (worker_hash must match --as);
# ready-for-merge auto-opens the MR record:
python3 scripts/task.py status <id> in-progress --as 1640ba9e
python3 scripts/task.py status <id> ready-for-merge --as 1640ba9e

# Worker blocks its own card when the task is impossible with the current
# permissions (--reason is mandatory; see "Communication & escalation policy"):
python3 scripts/task.py status <id> blocked --as 1640ba9e \
  --reason "needs write access to the API contract to fix the endpoint"

# Process lands the worker's sub work into the feat branch (after the user's
# per-feature approval, relayed via concept; NOT_MAINTAIN_APPROVAL=true skips
# the gate) — squash merge + ONE commit per sub/bug branch:
git checkout feat/1640ba9e-task-table-component
git merge --squash sub/1640ba9e-task-table-component
git add -A && git commit -m "merge: squash sub/1640ba9e-task-table-component"

# The ONE CI round — the last moment before the feat branch lands into dev:
make lint && make test && make build

# Green: squash-land the feat branch into dev (the merge moment), close the
# task, and delete the whole branch hierarchy:
git checkout dev
git merge --squash feat/1640ba9e-task-table-component
git add -A && git commit -m "merge: squash feat/1640ba9e-task-table-component"
python3 scripts/task.py status <id> merged --as ab12cd34
python3 scripts/task.py ci <id> green --as ab12cd34        # auto-closes (done)
git branch -d feat/1640ba9e-task-table-component sub/1640ba9e-task-table-component

# Red CI: NOTHING is merged — save output, record red, file the bug with the
# context file, reopen for the same worker on a bug branch (from the feat
# branch, created by process):
python3 scripts/task.py ci <id> red docs/bugs/ci-task-table-1.log --as ab12cd34
python3 scripts/task.py bug <id> 1640ba9e fix-task-table high \
  docs/bugs/ci-task-table-1.log --as ab12cd34
python3 scripts/task.py status <id> in-progress --as ab12cd34
git branch bug/1640ba9e-fix-task-table feat/1640ba9e-task-table-component
# the worker resumes its session and fixes on the bug branch

# Process reopens a blocked task:
python3 scripts/task.py status <id> in-progress --as ab12cd34

# Read-only:
python3 scripts/task.py list            # all tasks
python3 scripts/task.py list todo       # only tasks in status todo
python3 scripts/task.py show <id>       # incl. MR records, bugs, history
```

Deprecated: `assign-tester` is rejected with a deprecation error (QA is CI
run by the process; `tester_hash` is kept but unused).

Test suite for the DB interface and the feature opener (runs entirely in a
scratch directory under /tmp/opencode): `bash scripts/test-task.sh`.

Convenience wrappers: `make task-list`, `make task-show ID=1`.

### Session records (`docs/sessions/`)

One file per sub-agent instance, created from `docs/sessions/_template.md`:

- `scripts/session.sh new <role> <parent> <task> <branch>` — generates a fresh
  8-hex `<hash>`, creates `docs/sessions/<hash>.md`, prints the hash.
- `scripts/session.sh set <hash> <field> <value>` — update one field.
- `scripts/session.sh close <hash> <done|failed|blocked> "<report>"` — sets
  `finished` + `status` and fills the `## Report` section.
- `scripts/session.sh list [status]` — overview of all sessions.

Fields: `hash`, `role`, `opencode-session`, `parent`, `task`, `branch`,
`status` (`running` | `done` | `failed` | `blocked`), `started`, `finished`,
and a `## Report` section. Session files **are committed** — they are the
durable record of who did what.

### Log files (`docs/logs/`)

- `scripts/log.sh log <hash> "<message>"` — appends a UTC-timestamped
  `[<role>] <message>` line to `docs/logs/<hash>.log` (the role is read from
  the session record; if none exists, `<unknown>` is used).
- `make log-tail HASH=1640ba9e` — tail an instance's log.
- Log files are **not committed** (`docs/logs/` is gitignored; log files stay
  local as a runtime trail, the durable audit record lives in `task_log` and
  the committed session files).

### Resetting the task DB

The DB is runtime state. To reset it to empty for real use:

```bash
rm -f tasks.db tasks.db-wal tasks.db-shm
python3 scripts/task.py init     # recreates an empty schema
```

### Resource limits

Worker sessions are bounded by a **steps cap** in the agent config
(`steps: 200` for worker) plus OpenCode's automatic compaction. OpenCode
does not support a per-agent token-context cap (agent options are
model/steps/permissions only), so a token limit is approximated by these
levers. Ask the **devops agent** to tune the caps (they are environment
settings, user-tunable at the user's direction).
