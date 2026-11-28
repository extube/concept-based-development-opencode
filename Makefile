# Concept-based development harness — coordination targets.
#
# Product targets (setup/dev/build/test/lint) are PLACEHOLDERS: the
# architect fills them in when scaffolding the project (see
# docs/ARCHITECTURE.md). The coordination targets below are final.

.DEFAULT_GOAL := help
TASK_DB := tasks.db

.PHONY: help hooks setup dev build test lint clean task-list task-show session-list log-tail test-concept

help: ## Show this help
	@echo "concept-based development harness"
	@echo
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-14s %s\n", $$1, $$2}'

hooks: ## Activate the repo git hooks (squash-only + concept-object guards)
	git config core.hooksPath .githooks

setup: ## PLACEHOLDER — install dependencies (architect makes real)
	@echo "placeholder: the architect fills this in when scaffolding (docs/ARCHITECTURE.md)"

dev: ## PLACEHOLDER — run the dev server (architect makes real)
	@echo "placeholder: the architect fills this in when scaffolding (docs/ARCHITECTURE.md)"

build: ## PLACEHOLDER — production build (architect makes real)
	@echo "placeholder: the architect fills this in when scaffolding (docs/ARCHITECTURE.md)"

test: ## PLACEHOLDER — run the test suite (architect makes real)
	@echo "placeholder: the architect fills this in when scaffolding (docs/ARCHITECTURE.md)"

lint: ## PLACEHOLDER — lint everything (architect makes real)
	@echo "placeholder: the architect fills this in when scaffolding (docs/ARCHITECTURE.md)"

clean: ## Remove build artifacts (architect adjusts)
	rm -rf dist build coverage

# --- coordination wrappers -------------------------------------------------

task-list: ## List tasks (make task-list [STATUS=todo])
	@python3 scripts/task.py list $(STATUS)

task-show: ## Show one task (make task-show ID=1)
	@test -n "$(ID)" || { echo "usage: make task-show ID=1"; exit 1; }
	@python3 scripts/task.py show $(ID)

session-list: ## List session records (make session-list [STATUS=running])
	@bash scripts/session.sh list $(STATUS)

log-tail: ## Tail an instance log (make log-tail HASH=1640ba9e)
	@test -n "$(HASH)" || { echo "usage: make log-tail HASH=1640ba9e"; exit 1; }
	@tail -n 20 docs/logs/$(HASH).log 2>/dev/null || echo "no log for $(HASH)"

test-concept: ## Run the concept-object test suite (hooks + scripts, scratch repo)
	@bash scripts/test-concept.sh
