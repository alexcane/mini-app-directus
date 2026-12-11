.DEFAULT_GOAL := help
SHELL := /bin/bash

DC := docker compose
CLI := $(DC) exec -T directus node /directus/cli.js
# One-off SQL client container (see compose.yaml), same for both DB modes.
DBC_RUN := $(DC) run --rm --no-deps -T
DBC := $(DBC_RUN) dbclient
SNAPSHOT ?= snapshots/schema.yaml
# Evaluated once, so the file written and the file announced are the same.
DUMP ?= backups/$(shell date +%Y%m%d-%H%M%S).sql.gz
DUMP := $(DUMP)

-include .env

# Containerized DB when compose.db.yaml is loaded, otherwise an existing DB server.
DB_IN_DOCKER := $(findstring compose.db.yaml,$(COMPOSE_FILE))

.PHONY: help check init env config up down restart ps logs pull update shell db-shell \
        db-create snapshot schema-diff schema-apply dump restore deploy new reset open \
        portal-install portal-dev portal-build

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(firstword $(MAKEFILE_LIST)) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

check: ## Preflight checks: host, project, .env, database (before .env: env=prod db=external)
	@CHECK_ENV="$(env)" CHECK_DB="$(db)" bash scripts/check.sh

init: ## Create .env with random secrets: [env=prod] [db=external] (no-op if .env exists)
	@if [ -f .env ]; then echo ".env already exists, skipping."; exit 0; fi; \
	case "$(env)" in local|"") ;; prod) ;; *) echo "Unknown env '$(env)' (local|prod)."; exit 1;; esac; \
	case "$(db)" in container|"") ;; external) [ "$(env)" = "prod" ] || { echo "db=external needs env=prod (local always uses the containerized DB)."; exit 1; } ;; *) echo "Unknown db '$(db)' (container|external)."; exit 1;; esac; \
	cp .env.example .env; \
	sed -i.bak \
	  -e "s|^SECRET=.*|SECRET=$$(openssl rand -hex 32)|" \
	  -e "s|^ADMIN_PASSWORD=.*|ADMIN_PASSWORD=$$(openssl rand -hex 12)|" \
	  -e "s|^DB_PASSWORD=.*|DB_PASSWORD=$$(openssl rand -hex 16)|" \
	  -e "s|^DB_ROOT_PASSWORD=.*|DB_ROOT_PASSWORD=$$(openssl rand -hex 16)|" \
	  .env; \
	if [ "$(env)" = "prod" ] && [ "$(db)" = "external" ]; then \
	  sed -i.bak \
	    -e "s|^COMPOSE_FILE=.*|COMPOSE_FILE=compose.yaml:compose.prod.yaml|" \
	    -e "s|^LOG_LEVEL=.*|LOG_LEVEL=warn|" \
	    -e "s|^DB_HOST=.*|DB_HOST=change-me|" \
	    -e "/^# Containerized DB only./d" -e "/^DB_ROOT_PASSWORD=/d" \
	    .env; \
	  echo "Prod .env created for an existing DB server. In .env, set PUBLIC_URL, ADMIN_EMAIL,"; \
	  echo "DB_HOST / DB_PORT / DB_DATABASE / DB_USER (and DB_PASSWORD if the user already exists),"; \
	  echo "then 'make db-create' (creates the database and user if missing) and 'make up'."; \
	elif [ "$(env)" = "prod" ]; then \
	  sed -i.bak \
	    -e "s|^COMPOSE_FILE=.*|COMPOSE_FILE=compose.yaml:compose.db.yaml:compose.prod.yaml|" \
	    -e "s|^LOG_LEVEL=.*|LOG_LEVEL=warn|" \
	    .env; \
	  echo "Prod .env created (containerized DB). Set PUBLIC_URL and ADMIN_EMAIL in .env before 'make up'."; \
	else \
	  echo "Local .env created. Admin credentials are in .env (ADMIN_EMAIL / ADMIN_PASSWORD)."; \
	fi; \
	rm -f .env.bak

env: ## Show which environment and DB mode this .env selects
	@echo "COMPOSE_FILE=$(COMPOSE_FILE)"
	@echo "Database: $(if $(DB_IN_DOCKER),containerized (MariaDB in Docker),existing server $(DB_HOST):$(DB_PORT)) / $(DB_DATABASE)"

config: ## Print the merged Compose config actually used
	$(DC) config

up: ## Start the stack and wait until Directus is healthy
	$(DC) up -d --wait
	@echo "Directus is up: $(PUBLIC_URL)"

down: ## Stop the stack (data is kept)
	$(DC) down

restart: ## Restart Directus (e.g. after changing .env)
	$(DC) up -d --wait --force-recreate directus

ps: ## Show container status
	$(DC) ps

logs: ## Follow logs (s=database to pick a service)
	$(DC) logs -f --tail=100 $(s)

pull: ## Pull the images pinned in compose.yaml
	$(DC) pull

update: pull ## Pull images and recreate containers (after bumping versions in compose.yaml)
	$(DC) up -d --wait

shell: ## Open a shell in the Directus container
	$(DC) exec directus sh

db-shell: ## Open a SQL client as the app user (containerized DB or existing server)
	$(DC) run --rm --no-deps dbclient sh -c 'mariadb -h"$$DB_HOST" -P"$$DB_PORT" -u"$$DB_USER" "$$DB_DATABASE"'

db-create: ## Existing DB server: create database and user if missing [admin=root] [user_host=%]
	@if [ -n "$(DB_IN_DOCKER)" ]; then echo "The containerized DB creates its database and user itself: nothing to do."; exit 0; fi; \
	read -s -p "Password of '$(or $(admin),root)' on $(DB_HOST):$(DB_PORT): " pw; echo; \
	MYSQL_PWD="$$pw" $(DBC_RUN) -e MYSQL_PWD -e ADMIN_USER="$(or $(admin),root)" -e DB_USER_HOST="$(or $(user_host),%)" dbclient sh -s < scripts/db-create.sh

snapshot: ## Export the data model to $(SNAPSHOT)
	$(CLI) schema snapshot --yes /directus/$(SNAPSHOT)

schema-diff: ## Preview what schema-apply would change (dry run)
	$(CLI) schema apply --dry-run /directus/$(SNAPSHOT)

schema-apply: ## Apply $(SNAPSHOT) to the database, then restart Directus
	$(CLI) schema apply --yes /directus/$(SNAPSHOT)
	@# The CLI runs in its own process: the server keeps its cached schema until restarted.
	$(MAKE) restart

dump: ## Dump the database to backups/ (gzipped)
	@mkdir -p backups
	set -o pipefail; $(DBC) sh -c 'mariadb-dump -h"$$DB_HOST" -P"$$DB_PORT" -u"$$DB_USER" --single-transaction --no-tablespaces "$$DB_DATABASE"' | gzip > $(DUMP) \
	  || { rm -f $(DUMP); echo "Dump failed."; exit 1; }
	@echo "Dump written to $(DUMP)"

restore: ## Restore a dump: make restore f=backups/xxx.sql.gz
	@test -n "$(f)" || (echo "Usage: make restore f=backups/xxx.sql.gz" && exit 1)
	set -o pipefail; gunzip -c $(f) | $(DBC) sh -c 'mariadb -h"$$DB_HOST" -P"$$DB_PORT" -u"$$DB_USER" "$$DB_DATABASE"'
	$(MAKE) restart

deploy: ## Prod update: check, git pull, dump, new images, schema (y=1 skips the prompt)
	@case "$(COMPOSE_FILE)" in *compose.prod.yaml*) ;; *) echo "deploy is meant for a prod .env (COMPOSE_FILE=$(COMPOSE_FILE))."; exit 1;; esac
	@$(MAKE) --no-print-directory check || { echo; echo "Deploy aborted by the preflight check: fix the ✗ items above. Nothing was changed."; exit 1; }
	@git diff --quiet && git diff --cached --quiet || (echo "Uncommitted changes in this checkout, aborting." && exit 1)
	@$(DC) ps --status running --services | grep -qx directus || (echo "Stack is not running: start it with 'make up' first." && exit 1)
	git pull --ff-only
	$(MAKE) dump
	$(MAKE) update
	@if [ ! -f $(SNAPSHOT) ]; then echo "No $(SNAPSHOT): schema left unchanged."; exit 0; fi; \
	$(MAKE) schema-diff; \
	if [ "$(y)" != "1" ]; then \
	  read -p "Apply these schema changes? A dump was just taken. [y/N] " ok; \
	  [ "$$ok" = "y" ] || { echo "Schema not applied. Run 'make schema-apply' later."; exit 0; }; \
	fi; \
	$(MAKE) schema-apply
	@echo "Deploy done: $(PUBLIC_URL)"

new: ## Duplicate this project: make new name=my-app [port=8056] [dir=..]
	@set -euo pipefail; \
	name="$(name)"; port="$(port)"; dir="$(if $(dir),$(dir),$(abspath ..))"; dir="$${dir/#\~/$$HOME}"; \
	[[ "$$name" =~ ^[a-z0-9][a-z0-9_-]*$$ ]] || { echo "Usage: make new name=my-app [port=8056] [dir=..] (name: lowercase letters, digits, - and _)"; exit 1; }; \
	[[ -z "$$port" || "$$port" =~ ^[0-9]+$$ ]] || { echo "port must be a number."; exit 1; }; \
	[[ -d "$$dir" ]] || { echo "Directory $$dir does not exist."; exit 1; }; \
	dest="$$dir/$$name"; \
	[[ ! -e "$$dest" ]] || { echo "$$dest already exists, aborting."; exit 1; }; \
	git diff --quiet HEAD -- 2>/dev/null || echo "Note: uncommitted changes are not copied (only HEAD is)."; \
	mkdir -p "$$dest"; \
	git archive HEAD | tar -x -C "$$dest"; \
	cd "$$dest"; \
	sed -i.bak "s|^COMPOSE_PROJECT_NAME=.*|COMPOSE_PROJECT_NAME=$$name|" .env.example; \
	if [[ -n "$$port" ]]; then \
	  db_port=$$((port - 8055 + 3306)); \
	  sed -i.bak \
	    -e "s|^DIRECTUS_PORT=.*|DIRECTUS_PORT=$$port|" \
	    -e "s|^DB_PORT_HOST=.*|DB_PORT_HOST=$$db_port|" \
	    -e "s|^PUBLIC_URL=http://localhost:.*|PUBLIC_URL=http://localhost:$$port|" \
	    .env.example; \
	  for p in $$port $$db_port; do \
	    if lsof -nP -iTCP:$$p -sTCP:LISTEN >/dev/null 2>&1; then echo "Warning: port $$p is already in use on this machine."; fi; \
	  done; \
	fi; \
	rm -f .env.example.bak; \
	sed -i.bak "1s|^# .*|# $$name|" README.md && rm -f README.md.bak; \
	git init -q -b main; \
	git add -A; \
	git commit -q -m "Initial commit from $(notdir $(CURDIR)) starter"; \
	echo "Created $$dest (COMPOSE_PROJECT_NAME=$$name$${port:+, Directus on port $$port, MariaDB on $$db_port})."; \
	echo "Next: cd $$dest && make init && make up"

reset: ## DANGER: delete containers, uploads and the containerized DB volume
	@echo "$(if $(DB_IN_DOCKER),This deletes the containerized database and the uploads of $(COMPOSE_PROJECT_NAME).,This deletes the uploads of $(COMPOSE_PROJECT_NAME). The database on $(DB_HOST) is NOT touched.)"; \
	read -p "Type 'yes' to continue: " ok; \
	[ "$$ok" = "yes" ] || (echo "Aborted." && exit 1)
	$(DC) down -v
	find uploads -mindepth 1 ! -name .gitkeep -delete

open: ## Open Directus in the browser (macOS)
	open $(PUBLIC_URL)

portal-install: ## Portal: install its dependencies (Node.js on this machine)
	npm --prefix portal ci

portal-dev: ## Portal: Vite dev server on http://localhost:5173/portal/
	npm --prefix portal run dev

portal-build: ## Portal: build into the extension's dist/ (then `make restart` in prod)
	npm --prefix portal run build
