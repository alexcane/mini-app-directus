# Local install

Development on your machine, MariaDB in a container. Everything listens on `127.0.0.1` only.

## Prerequisites

- Docker Desktop (with Docker Compose v2)
- `git`, `make`, `openssl` (macOS: Xcode Command Line Tools)

## 1. Create the project

From the starter (or any project based on it):

```bash
make new name=my-app              # ../my-app, ports 8055 / 3306
make new name=my-app port=8056    # if another project already runs: 8056 / 3307
cd ../my-app
```

## 2. Match the production database version

Decide where it will be deployed **now**, before the first start:

| Prod target | `image:` in `compose.db.yaml` |
| --- | --- |
| VPS with containerized DB | keep `mariadb:12.3` |
| Synology (MariaDB 10 package) | the Synology's version, e.g. `mariadb:10.11` |
| Other existing server | its version |

Local and prod must run the same MariaDB version, otherwise the go-live dump will not restore
(see [Same MariaDB version](../README.md#same-mariadb-version-in-local-and-prod-required)).
Commit the change.

## 3. Start

```bash
make init    # .env with random secrets
make check   # host, ports, .env: fix anything marked ✗
make up      # waits until Directus is healthy
make open    # http://localhost:8055
```

Admin credentials: `ADMIN_EMAIL` / `ADMIN_PASSWORD` in `.env` (used on the first start only).

## 4. Connect a SQL client (PhpStorm, TablePlus...)

| Setting | Value |
| --- | --- |
| Host / port | `127.0.0.1` / `DB_PORT_HOST` (3306) |
| User / password | `DB_USER` / `DB_PASSWORD` from `.env` |
| Database | `DB_DATABASE` |

Or `make db-shell` in the terminal.

## 5. Push to a git remote

```bash
git remote add origin git@github.com:me/my-app.git
git push -u origin main
```

`.env`, `uploads/` and `backups/` are git-ignored.

## Daily work

- **Data model**: edit collections and fields in Directus, then `make snapshot` and commit
  `snapshots/schema.yaml`. That file is what `make deploy` applies in prod.
- **Extensions**: put built extensions in `extensions/`; they auto-reload locally.
- **Logs**: `make logs`, `make logs s=database`.
- **After editing `.env`**: `make restart`.
- **Backup / restore**: `make dump`, `make restore f=backups/<file>.sql.gz`.
- **Start over**: `make reset` (deletes the local database and uploads).

Next: deploy on a [VPS](vps-install.md) or a [Synology](synology-install.md).
