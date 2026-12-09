.DEFAULT_GOAL := help
SHELL := /bin/bash

DC := docker compose
CLI := $(DC) exec -T directus node /directus/cli.js
SNAPSHOT ?= snapshots/schema.yaml
DUMP ?= backups/$(shell date +%Y%m%d-%H%M%S).sql.gz

-include .env

.PHONY: help init env config up down restart ps logs pull update shell db-shell \
        snapshot schema-diff schema-apply dump restore deploy reset open

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(firstword $(MAKEFILE_LIST)) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

init: ## Create .env with random secrets (env=prod for a server; no-op if .env exists)
	@if [ -f .env ]; then echo ".env already exists, skipping."; exit 0; fi; \
	case "$(env)" in local|"") ;; prod) ;; *) echo "Unknown env '$(env)' (local|prod)."; exit 1;; esac; \
	cp .env.example .env; \
	sed -i.bak \
	  -e "s|^SECRET=.*|SECRET=$$(openssl rand -hex 32)|" \
	  -e "s|^ADMIN_PASSWORD=.*|ADMIN_PASSWORD=$$(openssl rand -hex 12)|" \
	  -e "s|^DB_PASSWORD=.*|DB_PASSWORD=$$(openssl rand -hex 16)|" \
	  -e "s|^DB_ROOT_PASSWORD=.*|DB_ROOT_PASSWORD=$$(openssl rand -hex 16)|" \
	  .env; \
	if [ "$(env)" = "prod" ]; then \
	  sed -i.bak \
	    -e "s|^COMPOSE_FILE=.*|COMPOSE_FILE=compose.yaml:compose.prod.yaml|" \
	    -e "s|^LOG_LEVEL=.*|LOG_LEVEL=warn|" \
	    .env; \
	  echo "Prod .env created. Set PUBLIC_URL and ADMIN_EMAIL in .env before 'make up'."; \
	else \
	  echo "Local .env created. Admin credentials are in .env (ADMIN_EMAIL / ADMIN_PASSWORD)."; \
	fi; \
	rm -f .env.bak

env: ## Show which environment (Compose files) this .env selects
	@echo "COMPOSE_FILE=$(COMPOSE_FILE)"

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

db-shell: ## Open a MariaDB client as the app user
	$(DC) exec database sh -c 'mariadb -u"$$MARIADB_USER" -p"$$MARIADB_PASSWORD" "$$MARIADB_DATABASE"'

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
	$(DC) exec -T database sh -c 'mariadb-dump -uroot -p"$$MARIADB_ROOT_PASSWORD" --single-transaction --routines "$$MARIADB_DATABASE"' | gzip > $(DUMP)
	@echo "Dump written to $(DUMP)"

restore: ## Restore a dump: make restore f=backups/xxx.sql.gz
	@test -n "$(f)" || (echo "Usage: make restore f=backups/xxx.sql.gz" && exit 1)
	gunzip -c $(f) | $(DC) exec -T database sh -c 'mariadb -uroot -p"$$MARIADB_ROOT_PASSWORD" "$$MARIADB_DATABASE"'
	$(MAKE) restart

deploy: ## Prod update: git pull, dump, new images, schema (y=1 skips the prompt)
	@case "$(COMPOSE_FILE)" in *compose.prod.yaml*) ;; *) echo "deploy is meant for a prod .env (COMPOSE_FILE=$(COMPOSE_FILE))."; exit 1;; esac
	@git diff --quiet && git diff --cached --quiet || (echo "Uncommitted changes in this checkout, aborting." && exit 1)
	@$(DC) ps --status running --services | grep -qx database || (echo "Stack is not running: start it with 'make up' first." && exit 1)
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

reset: ## DANGER: delete containers, database volume and uploads
	@read -p "This deletes the database and uploads of $(COMPOSE_PROJECT_NAME). Type 'yes': " ok; \
	[ "$$ok" = "yes" ] || (echo "Aborted." && exit 1)
	$(DC) down -v
	find uploads -mindepth 1 ! -name .gitkeep -delete

open: ## Open Directus in the browser (macOS)
	open $(PUBLIC_URL)
