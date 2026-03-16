.PHONY: install install-py install-node lint lint-js lint-py test test-js test-py typecheck ci clean help

## — Setup ——————————————————————————————————————————————————

install: install-py install-node  ## Install all dependencies

install-node:  ## Install Node.js dependencies
	pnpm install

install-py:  ## Install Python dependencies (uses .venv)
	python3 -m venv .venv
	.venv/bin/pip install -r crew/requirements.txt

## — Quality ——————————————————————————————————————————————————

lint: lint-js lint-py  ## Run all linters

lint-js:  ## Lint JavaScript (webhook)
	pnpm -r lint

lint-py:  ## Lint Python (crew)
	.venv/bin/ruff check crew/

typecheck:  ## TypeScript type check (webhook)
	pnpm -r typecheck

format:  ## Auto-format all code
	pnpm -r --if-present format
	.venv/bin/ruff format crew/

## — Tests ——————————————————————————————————————————————————

test: test-js test-py  ## Run all tests

test-js:  ## Run JavaScript tests
	pnpm -r test

test-py:  ## Run Python tests
	.venv/bin/python -m pytest crew/tests/ -v

## — CI ——————————————————————————————————————————————————

ci: lint typecheck test  ## Full CI pipeline (lint + typecheck + test)

## — Cleanup ——————————————————————————————————————————————————

clean:  ## Remove build artifacts and caches
	rm -rf node_modules webhook/node_modules
	rm -rf .venv
	find . -type d -name __pycache__ -exec rm -rf {} + 2>/dev/null || true
	find . -name "*.pyc" -delete 2>/dev/null || true

## — Run ——————————————————————————————————————————————————

start-webhook:  ## Start the webhook server
	cd webhook && node server.js

dev-webhook:  ## Start webhook server in watch mode
	cd webhook && node --watch server.js

## — Help ——————————————————————————————————————————————————

help:  ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

.DEFAULT_GOAL := help
