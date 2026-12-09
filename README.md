# mini-app-directus

Starter pack: **Directus 12** (self-hosted) + **MariaDB 12.3 LTS**, driven by Docker Compose and a small Makefile.

## Quick start

```bash
make init   # creates .env with random secrets
make up     # starts the stack and waits until it is healthy
make open   # opens http://localhost:8055
```

Admin credentials: `ADMIN_EMAIL` / `ADMIN_PASSWORD` in `.env` (used on the first boot only).

## Commands

Run `make` to list them all.

| Command | What it does |
| --- | --- |
| `make up` / `make down` | Start / stop (data is kept) |
| `make restart` | Recreate Directus after editing `.env` |
| `make logs` / `make logs s=database` | Follow logs |
| `make shell` / `make db-shell` | Shell in Directus / MariaDB client |
| `make snapshot` / `make schema-apply` | Export / apply the data model (`snapshots/schema.yaml`) |
| `make dump` / `make restore f=…` | Database backup / restore (`backups/`) |
| `make update` | Pull images pinned in `.env` and recreate |
| `make reset` | **Deletes** the database volume and uploads |

## Layout

```
compose.yaml    # services: database (MariaDB), directus
.env.example    # template, copied to .env by `make init`
extensions/     # custom Directus extensions (auto-reloaded)
snapshots/      # schema snapshots, meant to be committed
uploads/        # uploaded files (git-ignored)
backups/        # SQL dumps (git-ignored)
```

## Duplicate for a new project

1. Copy the folder without `.env`, `uploads/*`, `backups/*` and `.git`.
2. In `.env.example`, change `COMPOSE_PROJECT_NAME` (it isolates containers and volumes).
3. To run it next to another project, change `DIRECTUS_PORT`, `DB_PORT_HOST` and `PUBLIC_URL`.
4. `make init && make up`.

To reuse a data model: copy `snapshots/schema.yaml` and run `make schema-apply`.

## Notes

- Ports are bound to `127.0.0.1` only.
- Directus 12 images no longer ship `npx`; the CLI is called with `node /directus/cli.js` (see the Makefile).
- Upgrading: bump `DIRECTUS_VERSION` in `.env`, run `make dump`, then `make update`.
