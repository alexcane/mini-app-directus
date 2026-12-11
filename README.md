# mini-app-directus

Starter pack: **Directus 12** (self-hosted) + **MariaDB**, with Docker Compose and a Makefile.
Develop locally, deploy on a VPS (containerized database) or on an existing MariaDB/MySQL server
such as a Synology.

## Quick start

```bash
make init    # .env with random secrets
make check   # preflight checks (host, ports, .env, database)
make up      # start, wait until healthy
make open    # http://localhost:8055 (credentials in .env)
```

`make` lists every command.

## Documentation

- [Documentation](docs/README.md): architecture, commands, local → prod cycle, database modes
- [Portal](docs/portal.md): Vue app at `/portal` for users without Studio access
- Guides: [Local](docs/guides/local-install.md) · [VPS](docs/guides/vps-install.md) · [Synology](docs/guides/synology-install.md)

New project from this one: `make new name=my-app` (see the [documentation](docs/README.md#start-a-new-project-from-this-one)).
