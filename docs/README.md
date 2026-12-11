# Documentation

Reference for the starter. For step-by-step installs, see the guides:

| Guide | When |
| --- | --- |
| [Local install](guides/local-install.md) | Development on your machine (containerized MariaDB) |
| [VPS install](guides/vps-install.md) | Production on a VPS, MariaDB in a container |
| [Synology install](guides/synology-install.md) | Production on a client's Synology, using its MariaDB 10 package |
| [Portal](guides/portal.md) | Expose collections to users without Studio access, at `/portal` |

The usual path is **local → prod**: develop locally, push to a git remote, clone on the server,
then update the server with `make deploy`.

## Architecture

Directus 12 runs in Docker. The database is either a MariaDB container or an existing
MySQL/MariaDB server. The configuration is split into layered Compose files; `COMPOSE_FILE`
in `.env` picks the layers. Docker Compose reads it natively, so `make` and plain
`docker compose` behave the same.

| File | Role |
| --- | --- |
| `compose.yaml` | Base: Directus (connects to `DB_HOST:DB_PORT`), the one-off `dbclient` SQL client, pinned image versions. **No host port.** |
| `compose.db.yaml` | Containerized MariaDB (volume, healthcheck); Directus waits for it. |
| `compose.override.yaml` | Local: Directus on `127.0.0.1:${DIRECTUS_PORT}`, MariaDB on `127.0.0.1:${DB_PORT_HOST}`, extensions auto-reload, no cache. |
| `compose.prod.yaml` | Prod: Directus on `127.0.0.1:${DIRECTUS_PORT}` for a reverse proxy, cache on. |

| Mode | `COMPOSE_FILE` | Created by |
| --- | --- | --- |
| Local | `compose.yaml:compose.db.yaml:compose.override.yaml` | `make init` |
| Prod, containerized DB | `compose.yaml:compose.db.yaml:compose.prod.yaml` | `make init env=prod` |
| Prod, existing DB server | `compose.yaml:compose.prod.yaml` | `make init env=prod db=external` |

`make env` shows the active mode, `make config` the merged Compose config.

- Every published port is bound to `127.0.0.1`: nothing is reachable from outside without a reverse proxy.
- `db-shell`, `dump`, `restore` and `db-create` go through the `dbclient` container, so they work the same in every mode.
- Image versions are pinned in `compose.yaml` and `compose.db.yaml`, hence versioned in git.

## Commands

Run `make` to list them all.

| Command | What it does |
| --- | --- |
| `make check [env=prod] [db=external]` | Preflight checks (see below) |
| `make init [env=prod] [db=external]` | Create `.env` with random secrets for the chosen mode |
| `make up` / `make down` | Start / stop (data is kept) |
| `make restart` | Recreate Directus after editing `.env` |
| `make env` / `make config` | Active mode / merged Compose config |
| `make logs` / `make logs s=database` | Follow logs |
| `make shell` / `make db-shell` | Shell in Directus / SQL client as the app user |
| `make db-create [admin=…] [user_host=…]` | Existing DB server: create the database and user if missing |
| `make snapshot` / `make schema-diff` / `make schema-apply` | Export / preview / apply the data model (`snapshots/schema.yaml`) |
| `make deploy [y=1]` | Prod update in one command (see below) |
| `make dump` / `make restore f=…` | Database backup / restore (`backups/`) |
| `make update` | Pull the pinned images and recreate the containers |
| `make new name=… [port=…] [dir=…]` | Duplicate this project (see below) |
| `make reset` | **Deletes** uploads and the containerized DB volume (an existing DB server is not touched) |

## Preflight checks

`make check` ([`scripts/check.sh`](../scripts/check.sh)) reads the host and the project and
changes nothing. Run it before a first `make up`, on your machine or on the server; it exits
with an error when something blocks. `make deploy` runs it first and aborts on a failure.

| Area | Checks |
| --- | --- |
| Host | `bash`, `git`, GNU `make`, `openssl`; Docker 20.10+ reachable (or permission denied: `sudo`); Compose 2.23.1+; free disk; memory for Docker; Node (optional: Directus ships its own, Node only builds extensions) |
| Project | git repository and upstream (needed by `make deploy`); directories present and, on Linux, writable by Directus (uid 1000); `.env` present, mode, no placeholder secrets; `COMPOSE_PROJECT_NAME` not used by another project; `PUBLIC_URL`, `ADMIN_EMAIL`; ports free; Compose config valid |
| Database | containerized: version, reachable when running. Existing server: connection as `DB_USER` (with the reason when it fails), privileges, collation, empty or not, tables not created by Directus, **same MariaDB version as local dev** |

Before `make init`, give the intended mode: `make check env=prod db=external` (host checks only).

## Development cycle (local → prod)

Rule of thumb: **the data model goes local → prod, the content goes prod → local.**
Never restore a local dump on a live prod.

| What | In git? | How it reaches prod |
| --- | --- | --- |
| Compose files, Makefile, extensions, image versions | yes | `make deploy` |
| Data model (collections, fields, relations) | yes, via `make snapshot` | `make deploy` |
| `.env` (secrets, URL) | no | `make init env=prod …` on the server |
| Database content, `uploads/` | no | once, at go-live (see the guides) |
| Roles, permissions, flows, settings | no (not in the schema snapshot) | recreate in prod, or Directus environment sync (`d6s sync`: same Directus version and DB vendor on both sides) |

1. **Local**: change the data model in Directus, run `make snapshot`, commit `snapshots/schema.yaml`.
2. **Push** to the remote.
3. **Server**: `make deploy`, which
   - refuses to run on a non-prod `.env`;
   - runs `make check` and stops before changing anything if a check fails (warnings do not block);
   - refuses to run with uncommitted changes to tracked files, or with the stack down;
   - runs `git pull --ff-only`;
   - takes a `make dump` (stops if the dump fails);
   - pulls the pinned images and recreates the containers (Directus runs its migrations on startup);
   - shows `make schema-diff`, asks for confirmation (`y=1` to skip), then runs `make schema-apply`
     and restarts Directus.

`schema-apply` aligns the database on the snapshot: a field missing from the snapshot is
**dropped with its data**. Always read the diff. Fields created outside Directus (plain SQL,
no `directus_fields` entry) are not part of snapshots.

**Upgrading** Directus or MariaDB: bump the tag in `compose.yaml` / `compose.db.yaml`,
test locally with `make update`, commit, then `make deploy` on the server.

## Database

### Containerized (local, VPS)

Created on the first `make up` from `DB_DATABASE`, `DB_USER`, `DB_PASSWORD` and
`DB_ROOT_PASSWORD`. Data lives in the `<project>_db_data` Docker volume. The server only sets
`utf8mb4`; the collation is the server default for it, which is also what Directus tables get,
so database and tables always match.

### Existing server (Synology, client server)

`make init env=prod db=external` writes a `.env` without the MariaDB layer. Set `DB_HOST`,
`DB_PORT`, `DB_DATABASE`, `DB_USER` (and `DB_PASSWORD` if the user already exists), then either:

- **`make db-create`** (script: [`scripts/db-create.sh`](../scripts/db-create.sh)):
  connects as `admin=root` by default (the password is typed, never stored), creates the
  database (`utf8mb4`) and the user `DB_USER@'%'` (`user_host=172.%` to restrict it) with
  `DB_PASSWORD`, grants it all privileges on that database, and checks that Directus can
  connect. Existing objects are left untouched (an existing user keeps its password);
  safe to rerun.
- **or create them yourself** (phpMyAdmin, DBA) with the same statements:

  ```sql
  CREATE DATABASE directus CHARACTER SET utf8mb4;
  CREATE USER 'directus'@'172.%' IDENTIFIED BY '<DB_PASSWORD from .env>';
  GRANT ALL PRIVILEGES ON directus.* TO 'directus'@'172.%';
  ```

Directus needs all privileges on its database: it creates about 30 `directus_*` tables and
runs migrations on upgrades.

- **Server on the Docker host itself**: `DB_HOST=host.docker.internal`. The server must accept
  TCP connections from the Docker network (not only `127.0.0.1`), and the user host must allow
  it (`%` or `172.%`).
- **Remote server**: the connection is not encrypted (no `DB_SSL__*` set); keep it on a
  private network, or add Directus `DB_SSL__*` variables.
- Tested with MariaDB 10.11, 12.3 and MySQL 8.4. Directus supports the LTS versions of
  MySQL and MariaDB.

### Same MariaDB version in local and prod (required)

When prod runs another MariaDB version (e.g. 10.11 on a Synology), set the same tag in
`compose.db.yaml` **before the first local `make up`**. Versions do not share the same default
collation (`uca1400_ai_ci` on 11.x+, `general_ci` on 10.11): a dump of a 12.3 database does
**not** restore on 10.11 (foreign keys between tables of different collations are refused and
the restore stops halfway). Tested: 10.11 → 10.11 works, 12.3 → 10.11 fails.

If the local database already started on the wrong version: `make snapshot`, switch the tag,
`docker compose down -v` (local content is lost), `make up`, `make schema-apply`.

### Restore

`make restore` replaces the tables of the dump, **users included**: after a go-live restore,
log in with the accounts of the source database, not the `ADMIN_*` of the server's `.env`.
It is not atomic: restore on a fresh database, and take a `make dump` first.

## Start a new project from this one

```bash
make new name=my-app              # creates ../my-app
make new name=my-app port=8056    # Directus on 8056, MariaDB on 3307 (next to this one)
make new name=my-app dir=~/clients
```

`make new` copies the **committed** files only (`git archive HEAD`: no `.env`, uploads,
backups or history), sets `COMPOSE_PROJECT_NAME` (and the ports / `PUBLIC_URL` with `port`)
in `.env.example`, renames the README title, then runs `git init` with an initial commit.
It refuses an existing destination and warns when a port is already in use.

A committed `snapshots/schema.yaml` comes along: `make schema-apply` in the new project starts
from the same data model; delete it to start empty.

## Layout

```
compose.yaml            # base: directus + dbclient, pinned image versions
compose.db.yaml         # containerized MariaDB layer
compose.override.yaml   # local layer
compose.prod.yaml       # prod layer
.env.example            # template, copied to .env by `make init`
extensions/             # custom Directus extensions
snapshots/              # schema snapshots, committed
uploads/                # uploaded files (git-ignored)
backups/                # SQL dumps (git-ignored)
scripts/db-create.sh    # used by `make db-create`
docs/                   # this documentation
```

## Notes

- Directus 12 images no longer ship `npx`; the CLI is called with `node /directus/cli.js`.
- A `COMPOSE_FILE` exported in your shell wins over `.env`: keep it unset.
- Directus logs a collation warning listing JSON columns: MariaDB stores JSON as
  `longtext` with `utf8mb4_bin`. It is harmless.
- macOS ships GNU make 3.81: the Makefile avoids features of newer versions.
