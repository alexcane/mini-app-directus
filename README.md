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
| `compose.yaml` | Base: services, volumes, healthchecks. **No host port.** |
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
| `make snapshot` / `make schema-apply` | Export / apply the data model (`snapshots/schema.yaml`) |
| `make dump` / `make restore f=…` | Database backup / restore (`backups/`) |
| `make update` | Pull images pinned in `.env` and recreate |
| `make reset` | **Deletes** the database volume and uploads |

## Layout

```
compose.yaml            # base services: database (MariaDB), directus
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
git -C ~/dev/mini-app-directus archive --format=tar --prefix=mon-projet/ HEAD | tar -x -C ~/dev
cd ~/dev/mon-projet && git init -b main
```

1. In `.env.example`, change `COMPOSE_PROJECT_NAME` (it isolates containers and volumes).
2. Local only, to run it next to another project: change `DIRECTUS_PORT`, `DB_PORT_HOST` and `PUBLIC_URL`.
3. `make init && make up`.

To reuse a data model: copy `snapshots/schema.yaml` and run `make schema-apply`.

## Notes

- Every published port is bound to `127.0.0.1`: nothing is reachable from outside without a reverse proxy.
- Directus 12 images no longer ship `npx`; the CLI is called with `node /directus/cli.js` (see the Makefile).
- Upgrading: bump `DIRECTUS_VERSION` in `.env`, run `make dump`, then `make update`.
- A `COMPOSE_FILE` exported in your shell wins over `.env`: keep it unset.
