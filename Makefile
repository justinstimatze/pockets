# Version is derived from the git tag; `git tag vX.Y.Z` is the single source of truth.
VERSION := $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)
PREFIX ?= $(HOME)/.local

.PHONY: install install-hook test lint version

install:
	install -d $(PREFIX)/bin
	sed 's/^VERSION=dev$$/VERSION=$(VERSION)/' pockets > $(PREFIX)/bin/pockets
	chmod 755 $(PREFIX)/bin/pockets

install-hook:
	install -d $(HOME)/.claude/hooks
	install -m 755 hooks/claude-code-guard.sh $(HOME)/.claude/hooks/pockets-guard.sh
	@echo "Add $(HOME)/.claude/hooks/pockets-guard.sh as a PreToolUse hook with matcher Bash (see README)."

test:
	./test.sh
	./hooks/test.sh

lint:
	shellcheck pockets test.sh hooks/*.sh

version:
	@echo $(VERSION)
