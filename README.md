# mini-app-directus

Starter pack: **Directus 12** (self-hosted) + **MariaDB 12.3 LTS**, driven by Docker Compose and a small Makefile.
In prod, the database is either containerized or an existing MySQL/MariaDB server.

## Quick start (local)

```bash
make init   # creates .env with random secrets
make up     # starts the stack and waits until it is healthy
make open   # opens http://localhost:8055
```

Admin credentials: `ADMIN_EMAIL` / `ADMIN_PASSWORD` in `.env` (used on the first boot only).

## Environments

The stack is split into layered Compose files. `COMPOSE_FILE` in `.env` picks the layers;
Docker Compose reads it natively, so `make` and plain `docker compose` behave the same.

| File | Role |
| --- | --- |
| `compose.yaml` | Base: Directus (connects to `DB_HOST:DB_PORT`), the one-off `dbclient` SQL client, pinned versions. **No host port.** |
| `compose.db.yaml` | Containerized MariaDB (volume, healthcheck) and Directus waiting for it. |
| `compose.override.yaml` | Local: Directus on `127.0.0.1:${DIRECTUS_PORT}`, MariaDB on `127.0.0.1:${DB_PORT_HOST}`, extensions auto-reload, no cache. |
| `compose.prod.yaml` | Prod: Directus on `127.0.0.1:${DIRECTUS_PORT}` for a host reverse proxy, cache on. |

| Mode | `COMPOSE_FILE` | Created by |
| --- | --- | --- |
| Local | `compose.yaml:compose.db.yaml:compose.override.yaml` | `make init` |
| Prod, containerized DB | `compose.yaml:compose.db.yaml:compose.prod.yaml` | `make init env=prod` |
| Prod, existing DB server | `compose.yaml:compose.prod.yaml` | `make init env=prod db=external` |

`make env` shows the active mode, `make config` prints the merged config.
`db-shell`, `dump` and `restore` go through the `dbclient` container, so they work the same in every mode.

### Deploy on a server (VPS, client infrastructure)

**With a containerized database** (nothing else to install):

```bash
git clone <repo> mon-projet && cd mon-projet
make init env=prod   # edit .env: PUBLIC_URL=https://cms.example.com, ADMIN_EMAIL
make up
```

**On an existing MySQL / MariaDB server** (dedicated database for Directus):

```bash
git clone <repo> mon-projet && cd mon-projet
make init env=prod db=external
# edit .env: PUBLIC_URL, ADMIN_EMAIL, DB_HOST, DB_PORT, DB_DATABASE, DB_USER
#            (+ DB_PASSWORD if the user already exists on the server)
make db-create       # asks the server admin password; creates the database and user if missing
make up
```

`make db-create` (script: `scripts/db-create.sh`):
- connects as `admin=root` by default (`make db-create admin=dba`); the admin password is typed, never stored;
- creates the database (`utf8mb4`, server default collation) and the user `DB_USER@'%'`
  (`user_host=10.0.%` to restrict it) with `DB_PASSWORD`, then grants it all privileges on that database;
- leaves an existing database or user untouched (an existing user keeps its password) and is safe to rerun;
- checks at the end that Directus can connect with the `.env` credentials.

Without admin access on the server, ask the DBA for a database and a user with all privileges
on it (Directus creates about 30 `directus_*` tables and runs migrations on upgrades), then skip `db-create`.

Notes on the existing server:
- **Server on the Docker host itself**: use `DB_HOST=host.docker.internal`. MySQL/MariaDB must listen
  on the Docker bridge (e.g. `bind-address = 0.0.0.0` + firewall), not only on `127.0.0.1`,
  and the user host must allow the Docker network (`%` or `172.%`).
- **Remote server**: the connection is not encrypted (no `DB_SSL__*` set); keep it on a private network,
  or add Directus `DB_SSL__*` variables.
- Tested with MariaDB 12.3 and MySQL 8.4.

Then point the reverse proxy (HTTPS) to `127.0.0.1:${DIRECTUS_PORT}`. With nginx:

```nginx
location / {
    proxy_pass http://127.0.0.1:8055;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_http_version 1.1;                       # WebSockets
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    client_max_body_size 100m;                    # uploads
}
```

With a reverse proxy running in Docker (Traefik, Caddy...), remove `ports` from
`compose.prod.yaml` and attach `directus` to the proxy's network instead.

The containerized database is never published in prod: connect over SSH and use
`make db-shell` or `make dump`.

## Development cycle (local → prod)

Rule of thumb: **the data model goes local → prod, the content goes prod → local.**
Never restore a local dump on a live prod.

| What | In git? | How it reaches prod |
| --- | --- | --- |
| Compose files, Makefile, extensions, image versions | yes | `make deploy` |
| Data model (collections, fields, relations) | yes, via `make snapshot` | `make deploy` |
| `.env` (secrets, URL) | no | `make init env=prod` on the server |
| Database content, `uploads/` | no | once, at first go-live: `make dump` / `make restore`, rsync `uploads/` |
| Roles, permissions, flows, settings | no (not in the schema snapshot) | recreate in prod, or Directus environment sync (`d6s sync`, same Directus version and DB vendor on both sides) |

1. **Local**: change the data model in Directus, then `make snapshot` and commit `snapshots/schema.yaml`.
2. **Push** to the remote.
3. **Server**: `make deploy`, which:
   - refuses to run on a non-prod `.env`, with local changes, or with the stack down;
   - `git pull --ff-only`;
   - `make dump` (safety backup in `backups/`);
   - pulls the images pinned in `compose.yaml` and recreates the containers
     (Directus runs its own migrations on startup);
   - shows `make schema-diff`, asks for confirmation (`y=1` to skip), then `make schema-apply`.

`schema-apply` aligns the database on the snapshot: a field missing from the snapshot
is **dropped with its data**. Always read the diff.

Upgrading Directus or MariaDB: bump the tag in `compose.yaml`, test locally (`make update`),
commit, then `make deploy` on the server.

## Commands

Run `make` to list them all.

| Command | What it does |
| --- | --- |
| `make init [env=prod] [db=external]` | Create `.env` with random secrets for the chosen mode |
| `make up` / `make down` | Start / stop (data is kept) |
| `make restart` | Recreate Directus after editing `.env` |
| `make env` / `make config` | Active environment / merged Compose config |
| `make logs` / `make logs s=database` | Follow logs |
| `make shell` / `make db-shell` | Shell in Directus / SQL client as the app user |
| `make db-create [admin=…]` | Existing DB server: create the database and user if missing |
| `make snapshot` / `make schema-diff` / `make schema-apply` | Export / preview / apply the data model (`snapshots/schema.yaml`) |
| `make deploy` | Prod update in one command (see above) |
| `make dump` / `make restore f=…` | Database backup / restore (`backups/`) |
| `make update` | Pull images pinned in `compose.yaml` and recreate |
| `make new name=… [port=…]` | Duplicate this project (see below) |
| `make reset` | **Deletes** uploads and the containerized DB volume (an existing DB server is not touched) |

## Layout

```
compose.yaml            # base: directus + dbclient, pinned image versions
compose.db.yaml         # containerized MariaDB layer
compose.override.yaml   # local layer
compose.prod.yaml       # prod layer
.env.example            # template, copied to .env by `make init`
extensions/             # custom Directus extensions
snapshots/              # schema snapshots, meant to be committed
uploads/                # uploaded files (git-ignored)
backups/                # SQL dumps (git-ignored)
scripts/db-create.sh    # used by `make db-create`
```

## Start a new project from this one

```bash
make new name=my-app              # creates ../my-app
make new name=my-app port=8056    # Directus on 8056, MariaDB on 3307 (to run next to this one)
make new name=my-app dir=~/clients
cd ../my-app && make init && make up
```

`make new` copies the **committed** files only (`git archive HEAD`: no `.env`, uploads, backups or history),
sets `COMPOSE_PROJECT_NAME` (and the ports / `PUBLIC_URL` when `port` is given) in `.env.example`,
renames the README title, then runs `git init` with an initial commit.
It refuses an existing destination and warns when a port is already in use.

The committed `snapshots/schema.yaml`, if any, comes along: run `make schema-apply` in the new
project to start from the same data model, or delete it to start empty.

## Notes

- Every published port is bound to `127.0.0.1`: nothing is reachable from outside without a reverse proxy.
- Directus 12 images no longer ship `npx`; the CLI is called with `node /directus/cli.js` (see the Makefile).
- A `COMPOSE_FILE` exported in your shell wins over `.env`: keep it unset.
