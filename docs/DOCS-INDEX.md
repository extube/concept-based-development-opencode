# Docs index (agent reading map)

> This file is the ONLY doc auto-injected into agent sessions (token-budget
> rule: the full Concept/ARCHITECTURE/DESIGN/TZ texts are NOT injected —
> each agent reads exactly what its task needs).

| Agent / situation | Read |
| --- | --- |
| **worker** starting a task | Your task card's `criteria` **+ `test cases` + `constraints`** (task DB) + your `tz-section` in `docs/TZ.md` + the DESIGN sections that section references. Nothing else up front. |
| **process** | `docs/TZ.md` (the build-order feature/task split) + AGENTS.md |
| **architect** | `docs/ARCHITECTURE.md` + `docs/TZ.md` (the sections your pass amends) |
| **design** | `docs/DESIGN.md` (sections your rev touches) + the in-force concepts (`scripts/concept.sh list` → read the relevant `concept/` files) |
| **concept** | the `concept/` graph (whole, via `scripts/concept.sh list`) + current-pass docs as needed |
| **devops** | `AGENTS.md` + `.opencode/**` (environment ownership) |
| API contract | The project's API contract (e.g. OpenAPI/swagger.json), if one exists — read-only input |
| Concept graph (all agents, read-only) | `concept/` — in-force concepts via `scripts/concept.sh list`; only the concept agent edits it, landed files are immutable |
| Visual refs (gitignored, local only) | `docs/refs/*` |
| Rules of engagement (all agents) | `AGENTS.md` — communication/escalation, git flow, task/session/log system, QA-is-CI |

## Your tool permissions — KNOW THESE, never probe

**Denied commands are statically configured.** Do not test whether a
command is allowed — check this table first; if something you need is not
here, report it **once** ("PERMISSION NEEDED: <tool>") in your report and
work around it — never loop on denied probes.

| Agent | Shell allowed | Shell denied (examples) |
| --- | --- | --- |
| **worker** | `git status/add/commit/log/diff/show/checkout` · `git checkout -b sub/<hash>-*` / `git checkout -b bug/<hash>-*` (from its feat branch) · `make *` · `node *` · `npm run *` · `python3 scripts/task.py *` · `scripts/{task,log,session}.sh *` · `bash/sh scripts/*` | branch delete/rename · branching from `dev` · merge · push · commits on `dev` or the feat branch · anything not listed |
| **process** | `git checkout dev` · `git checkout feat/*` · `git merge --squash feat\|sub\|bug/*` + the single landing commit per squash · branch create/delete for `feat/*`+`sub/*`+`bug/*` · read-only `git status/log/diff/show *` · `task.py` · scripts · `make *` (the ONE CI round, on feat, pre-merge) | commits (other than the squash landing) · `git merge --no-ff`/plain merges · `git branch -f`/rebase · merges into `main` · spawning final-sweep agents · piping into non-allowlisted binaries (`head`, `tail`, `grep`, … — every subcommand of a compound command is checked; one miss denies the whole command) |
| **architect / design** | git read-only (log/show/diff); **design: no git writes**; architect commits only on its own doc branch | product-code edits, worker branches |
| **concept / devops (primary)** | broad (incl. merges into `dev`, config edits at user direction) | `git push * main` (approval-gated) · commit-identity overrides (mechanically denied) |
| **root (primary, full access)** | everything: shell, edits, subagents, environment settings — **never asks for permission**; may offer the owner options on genuinely ambiguous decisions | `git push * main` only (the owner-consent prompt — the single remaining gate) |
| **all** | file tools within the repo (workers deny: `AGENTS.md`, `Makefile`, `docs/{Concept,TZ}.md`, `docs/sessions/**`, `.opencode/**`) | edits to anything outside the repo |

Also true for every agent: `subagent` spawning is role-scoped (workers deny
all), the task DB is `scripts/task.py` only, and `/tmp/opencode` is the
approved scratch space.
