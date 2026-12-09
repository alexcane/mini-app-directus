.DEFAULT_GOAL := help
SHELL := /bin/bash

DC := docker compose
CLI := $(DC) exec directus node /directus/cli.js
SNAPSHOT ?= snapshots/schema.yaml
DUMP ?= backups/$(shell date +%Y%m%d-%H%M%S).sql.gz

-include .env

.PHONY: help init env config up down restart ps logs pull update shell db-shell \
        snapshot schema-apply dump restore reset open

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-14s\033[0m %s\n", $$1, $$2}'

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

pull: ## Pull the images pinned in .env
	$(DC) pull

update: pull ## Pull images and recreate containers (bump versions in .env first)
	$(DC) up -d --wait

shell: ## Open a shell in the Directus container
	$(DC) exec directus sh

db-shell: ## Open a MariaDB client as the app user
	$(DC) exec database sh -c 'mariadb -u"$$MARIADB_USER" -p"$$MARIADB_PASSWORD" "$$MARIADB_DATABASE"'

snapshot: ## Export the data model to $(SNAPSHOT)
	$(CLI) schema snapshot --yes /directus/$(SNAPSHOT)

schema-apply: ## Apply $(SNAPSHOT) to the database
	$(CLI) schema apply --yes /directus/$(SNAPSHOT)

dump: ## Dump the database to backups/ (gzipped)
	@mkdir -p backups
	$(DC) exec -T database sh -c 'mariadb-dump -uroot -p"$$MARIADB_ROOT_PASSWORD" --single-transaction --routines "$$MARIADB_DATABASE"' | gzip > $(DUMP)
	@echo "Dump written to $(DUMP)"

restore: ## Restore a dump: make restore f=backups/xxx.sql.gz
	@test -n "$(f)" || (echo "Usage: make restore f=backups/xxx.sql.gz" && exit 1)
	gunzip -c $(f) | $(DC) exec -T database sh -c 'mariadb -uroot -p"$$MARIADB_ROOT_PASSWORD" "$$MARIADB_DATABASE"'
	$(MAKE) restart

reset: ## DANGER: delete containers, database volume and uploads
	@read -p "This deletes the database and uploads of $(COMPOSE_PROJECT_NAME). Type 'yes': " ok; \
	[ "$$ok" = "yes" ] || (echo "Aborted." && exit 1)
	$(DC) down -v
	find uploads -mindepth 1 ! -name .gitkeep -delete

open: ## Open Directus in the browser (macOS)
	open $(PUBLIC_URL)
