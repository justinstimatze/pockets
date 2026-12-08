# Version is derived from the git tag; `git tag vX.Y.Z` is the single source of truth.
VERSION := $(shell git describe --tags --always --dirty 2>/dev/null || echo dev)
PREFIX ?= $(HOME)/.local

.PHONY: install test lint version

install:
	install -d $(PREFIX)/bin
	sed 's/^VERSION=dev$$/VERSION=$(VERSION)/' pockets > $(PREFIX)/bin/pockets
	chmod 755 $(PREFIX)/bin/pockets

test:
	./test.sh

lint:
	shellcheck pockets test.sh

version:
	@echo $(VERSION)
