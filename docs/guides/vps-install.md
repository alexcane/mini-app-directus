# VPS install (containerized database)

Production on a Linux VPS (Debian / Ubuntu), Directus and MariaDB in Docker, HTTPS through a
reverse proxy installed on the host. Prerequisite: the project runs locally and is pushed to a
git remote ([Local install](local-install.md)).

## 1. Prepare the server

- Docker Engine with the Compose plugin: follow the official Docker install for your distribution.
- `git`, `make`, `openssl`: `sudo apt install git make openssl`.
- A DNS record (e.g. `cms.example.com`) pointing to the server.
- Firewall: open 22, 80 and 443 only. Directus and MariaDB never listen on a public interface.

## 2. Clone and configure

```bash
sudo mkdir -p /srv && cd /srv
git clone git@github.com:me/my-app.git && cd my-app
make init env=prod
```

In `.env`:

```dotenv
PUBLIC_URL=https://cms.example.com
ADMIN_EMAIL=you@example.com
```

Keep the generated secrets. `make env` must show `compose.db.yaml` and `compose.prod.yaml`.

## 3. Start

```bash
make check           # fix anything marked ✗ (Docker, ports, .env, directory rights...)
make up
make schema-apply    # if snapshots/schema.yaml is committed
```

Directus answers on `127.0.0.1:8055` (`DIRECTUS_PORT`), MariaDB is not published.

## 4. Reverse proxy and HTTPS

**Caddy** (automatic certificates, WebSockets included), `/etc/caddy/Caddyfile`:

```
cms.example.com {
    reverse_proxy 127.0.0.1:8055
    request_body {
        max_size 100MB
    }
}
```

**nginx** (certificate with certbot):

```nginx
server {
    server_name cms.example.com;
    client_max_body_size 100m;                     # uploads

    location / {
        proxy_pass http://127.0.0.1:8055;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_http_version 1.1;                    # WebSockets
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
```

With a reverse proxy running in Docker (Traefik, Caddy...), remove `ports` from
`compose.prod.yaml` and attach `directus` to the proxy's network instead.

## 5. Go-live with local content (optional)

To start prod with the content prepared locally (same MariaDB version on both sides):

```bash
# local
make dump
scp backups/<file>.sql.gz server:/srv/my-app/backups/
rsync -a uploads/ server:/srv/my-app/uploads/

# server
make restore f=backups/<file>.sql.gz
```

The restore brings the local users along: log in with your local account. Do it once,
before the client starts editing; afterwards, content only flows prod → local.

## Updates

On your machine: change, `make snapshot` if the data model changed, commit, push. Then:

```bash
cd /srv/my-app && make deploy
```

It runs `make check` (and stops if anything fails), pulls, dumps, updates the images, shows the
schema diff and asks before applying it
(details in [Development cycle](../README.md#development-cycle-local--prod)).

## Backups

`make dump` writes `backups/<date>.sql.gz`. Daily at 3:00, keeping 14 days (`crontab -e`):

```cron
0 3 * * * cd /srv/my-app && make dump >/dev/null 2>&1 && find backups -name '*.sql.gz' -mtime +14 -delete
```

Copy `backups/` and `uploads/` off the server (restic, rsync, provider backups).

## Troubleshooting

- `make logs`: Directus logs; `make logs s=database`: MariaDB logs.
- `make env`: check the mode; `make config`: merged configuration.
- 502 from the proxy: Directus is not up yet or crashed (`make ps`, `make logs`).
