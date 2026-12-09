# Synology install (existing MariaDB)

Production on a client's Synology: Directus in Container Manager, database in the Synology
**MariaDB 10** package (the one phpMyAdmin manages). Typical path: develop locally, then deploy
here ([Local install](local-install.md)).

> Not tested on a real DSM yet. The DSM settings below (port, root access, menu names) are what
> to check; the Directus side was tested against MariaDB 10.11 in Docker.

## 0. Before developing: match the MariaDB version

Read the MariaDB 10 version in **Package Center** (DSM 7.2: 10.11.x). In your local project, set
the same version in `compose.db.yaml` (`image: mariadb:10.11`) **before the first local
`make up`**, and commit. A dump from MariaDB 12.3 does not restore on 10.11
(see [Same MariaDB version](../README.md#same-mariadb-version-in-local-and-prod-required)).

## 1. Packages

| Package | Source | For |
| --- | --- | --- |
| Container Manager | Synology | Docker + `docker compose` |
| MariaDB 10, phpMyAdmin | Synology | the database |
| Git Server | Synology | the `git` command |
| SynoCli Development Tools | SynoCommunity repository | `make` (check with `which make`) |

`bash`, `sed` and `openssl` are part of DSM. Enable SSH (Control Panel > Terminal & SNMP).

## 2. MariaDB settings

In the **MariaDB 10** package settings:

- note the **port** (usually **3307** for MariaDB 10, not 3306);
- enable **TCP/IP connection**: Directus connects over the network from its container.

If the DSM firewall is on, allow the Docker networks (`172.16.0.0/12`) on that port.

## 3. Database and user (phpMyAdmin)

The Synology `root` account is usually allowed from `localhost` only, so `make db-create`
(which connects from a container) would be refused. Create them in phpMyAdmin, **SQL** tab:

```sql
CREATE DATABASE my_app CHARACTER SET utf8mb4;
CREATE USER 'my_app'@'172.%' IDENTIFIED BY '<strong password>';
GRANT ALL PRIVILEGES ON my_app.* TO 'my_app'@'172.%';
```

`172.%` lets the Docker networks in, nothing else. Keep the charset only (no collation): Directus
tables then get the same collation as the database.

## 4. Clone and configure

Over SSH:

```bash
cd /volume1/docker
git clone <repo url> my-app && cd my-app
make init env=prod db=external
```

In `.env`:

```dotenv
PUBLIC_URL=https://cms.client.com
ADMIN_EMAIL=you@example.com
DB_HOST=host.docker.internal     # the Synology itself, seen from the container
DB_PORT=3307                     # MariaDB 10 package port
DB_DATABASE=my_app
DB_USER=my_app
DB_PASSWORD=<the password from step 3>
```

`make env` must show `compose.prod.yaml` without `compose.db.yaml`, and the database
`host.docker.internal:3307`.

If `host.docker.internal` does not answer, use the Synology LAN IP as `DB_HOST`
(the MariaDB user `172.%` may then need the LAN range instead).

## 5. Start

Docker needs root on DSM:

```bash
sudo make check           # host, .env, database connection and version: fix anything marked ✗
sudo make up
sudo make schema-apply    # if snapshots/schema.yaml is committed
```

If `sudo make` is not found (SynoCommunity binaries outside sudo's PATH), use
`sudo $(which make) up`.

Directus answers on `127.0.0.1:8055` on the Synology.

## 6. Reverse proxy and HTTPS (DSM)

Control Panel > Login Portal > Advanced > **Reverse Proxy** > Create:

| Field | Value |
| --- | --- |
| Source | HTTPS, `cms.client.com`, port 443 |
| Destination | HTTP, `localhost`, port 8055 |
| Custom header | Create > **WebSocket** (Directus realtime) |

Certificate: Control Panel > Security > Certificate, a Let's Encrypt certificate for
`cms.client.com`, assigned to that reverse proxy entry. The domain must reach the Synology
(router port forwarding 443, or the client's own access).

## 7. Go-live with local content (optional)

Same MariaDB version on both sides, fresh database:

```bash
# local
make dump
scp backups/<file>.sql.gz admin@nas:/volume1/docker/my-app/backups/
rsync -a uploads/ admin@nas:/volume1/docker/my-app/uploads/   # or File Station

# Synology
sudo make restore f=backups/<file>.sql.gz
```

The restore brings the local users along: log in with your local account. Afterwards, content
only flows prod → local.

## Updates

On your machine: change, `make snapshot` if the data model changed, commit, push. Then on the
Synology:

```bash
cd /volume1/docker/my-app && sudo make deploy
```

## Backups

- Database: `sudo make dump` (to `backups/`), or the client's own MariaDB backups.
- Schedule it in Control Panel > Task Scheduler > User-defined script (user root), with the full
  path of make (`which make`), as the task's PATH may not include it:
  `cd /volume1/docker/my-app && /usr/local/bin/make dump && find backups -name '*.sql.gz' -mtime +14 -delete`
- Include `/volume1/docker/my-app` (`uploads/`, `backups/`, `.env`) in Hyper Backup.

## Troubleshooting

`sudo make check` names most problems below with a hint.

- `Host '172.x.x.x' is not allowed to connect`: the MariaDB user host does not match the Docker
  network; check step 3, or connect via the LAN IP.
- `Can't connect to MySQL server on 'host.docker.internal'`: TCP/IP disabled, wrong port, or
  DSM firewall (step 2).
- `make logs`: Directus logs.
