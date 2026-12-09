# mini-app-directus

Starter pack: **Directus 12** (self-hosted) + **MariaDB 12.3 LTS**, driven by Docker Compose and a small Makefile.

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
| `compose.yaml` | Base: services, pinned image versions, volumes, healthchecks. **No host port.** |
| `compose.override.yaml` | Local: Directus on `127.0.0.1:${DIRECTUS_PORT}`, MariaDB on `127.0.0.1:${DB_PORT_HOST}`, extensions auto-reload, no cache. |
| `compose.prod.yaml` | Prod: Directus on `127.0.0.1:${DIRECTUS_PORT}` for a host reverse proxy, MariaDB not published, cache on. |

`make env` shows the active layers, `make config` prints the merged config.

### Deploy on a server (VPS, client infrastructure)

```bash
git clone <repo> mon-projet && cd mon-projet
make init env=prod   # prod .env: COMPOSE_FILE=compose.yaml:compose.prod.yaml, LOG_LEVEL=warn
# edit .env: PUBLIC_URL=https://cms.example.com, ADMIN_EMAIL
make up
```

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

The database is never published in prod: connect over SSH and use `make db-shell`
or `make dump`.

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
| `make init` / `make init env=prod` | Create `.env` (local / prod) with random secrets |
| `make up` / `make down` | Start / stop (data is kept) |
| `make restart` | Recreate Directus after editing `.env` |
| `make env` / `make config` | Active environment / merged Compose config |
| `make logs` / `make logs s=database` | Follow logs |
| `make shell` / `make db-shell` | Shell in Directus / MariaDB client |
| `make snapshot` / `make schema-diff` / `make schema-apply` | Export / preview / apply the data model (`snapshots/schema.yaml`) |
| `make deploy` | Prod update in one command (see above) |
| `make dump` / `make restore f=…` | Database backup / restore (`backups/`) |
| `make update` | Pull images pinned in `compose.yaml` and recreate |
| `make new name=… [port=…]` | Duplicate this project (see below) |
| `make reset` | **Deletes** the database volume and uploads |

## Layout

```
compose.yaml            # base services + pinned image versions
compose.override.yaml   # local layer
compose.prod.yaml       # prod layer
.env.example            # template, copied to .env by `make init`
extensions/             # custom Directus extensions
snapshots/              # schema snapshots, meant to be committed
uploads/                # uploaded files (git-ignored)
backups/                # SQL dumps (git-ignored)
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
