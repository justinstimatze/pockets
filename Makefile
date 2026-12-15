# Version is derived from the git tag; `git tag vX.Y.Z` is the single source of truth.
VERSION := $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)
PREFIX ?= $(HOME)/.local

HOST_NAME := io.github.justinstimatze.pockets
ifeq ($(shell uname),Darwin)
CHROME_HOSTS := $(HOME)/Library/Application Support/Google/Chrome/NativeMessagingHosts
else
CHROME_HOSTS := $(HOME)/.config/google-chrome/NativeMessagingHosts
endif
# The extension's id follows from the public key in its manifest, so it is the same on every machine.
EXTENSION_ID = $(shell jq -r .key extension/manifest.json | base64 -d | (sha256sum 2>/dev/null || shasum -a 256) | cut -c1-32 | tr 0-9a-f a-p)

GITLEAKS_COMMIT ?= 5f6ec56cfa6f8c67648d863582c7ae2f206d5c1c

.PHONY: install install-hook install-extension rules test lint version

install:
	install -d $(PREFIX)/bin
	sed 's/^VERSION=dev$$/VERSION=$(VERSION)/' pockets > $(PREFIX)/bin/pockets
	chmod 755 $(PREFIX)/bin/pockets
	install -m 755 pockets-host $(PREFIX)/bin/pockets-host

# Registers pockets-host with Chrome. Loading the extension itself is a step in Chrome: see README.
install-extension: install
	@command -v jq >/dev/null || { echo "install-extension needs jq"; exit 1; }
	install -d "$(CHROME_HOSTS)"
	jq -n --arg path "$(PREFIX)/bin/pockets-host" --arg origin "chrome-extension://$(EXTENSION_ID)/" \
	  '{name:"$(HOST_NAME)",description:"pockets catch",path:$$path,type:"stdio",allowed_origins:[$$origin]}' \
	  > "$(CHROME_HOSTS)/$(HOST_NAME).json"
	@echo "Registered $(HOST_NAME) for extension $(EXTENSION_ID)."
	@echo "Now load the extension: chrome://extensions, turn on Developer mode, Load unpacked, choose $(CURDIR)/extension"

install-hook:
	install -d $(HOME)/.claude/hooks
	install -m 755 hooks/claude-code-guard.sh $(HOME)/.claude/hooks/pockets-guard.sh
	install -m 755 hooks/claude-chrome-guard.sh $(HOME)/.claude/hooks/pockets-chrome-guard.sh
	@echo "Add $(HOME)/.claude/hooks/pockets-guard.sh as a PreToolUse hook with matcher Bash|Read|Grep|Glob,"
	@echo "and $(HOME)/.claude/hooks/pockets-chrome-guard.sh with matcher mcp__claude-in-chrome__.* (see README)."

# Regenerates extension/rules.generated.js from gitleaks' rules at GITLEAKS_COMMIT.
rules:
	curl -fsSL https://raw.githubusercontent.com/gitleaks/gitleaks/$(GITLEAKS_COMMIT)/config/gitleaks.toml \
	  | python3 -I -c 'import sys; open(sys.argv[1], "wb").write(sys.stdin.buffer.read())' .gitleaks.toml
	python3 -I extension/gen-rules.py .gitleaks.toml $(GITLEAKS_COMMIT) > extension/rules.generated.js
	rm -f .gitleaks.toml

test:
	./test.sh
	./hooks/test.sh
	if command -v node >/dev/null; then node extension/test/rules.test.js; fi

lint:
	shellcheck pockets pockets-host test.sh hooks/*.sh

version:
	@echo $(VERSION)
