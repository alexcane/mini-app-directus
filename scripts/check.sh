#!/usr/bin/env bash
# Preflight checks before a first start or deployment (local or prod). Run with `make check`.
# Read-only: changes nothing. Exit code 1 when at least one check fails.
#
# The mode comes from COMPOSE_FILE in .env. Without .env, from CHECK_ENV (local|prod)
# and CHECK_DB (container|external), set by `make check env=… db=…`.
# Compatible with bash 3.2 (macOS) and DSM.
set -u
cd "$(dirname "$0")/.." || exit 2
name_conflict=0

if [ -t 1 ]; then G=$'\033[32m'; Y=$'\033[33m'; R=$'\033[31m'; B=$'\033[1m'; D=$'\033[2m'; N=$'\033[0m'
else G=; Y=; R=; B=; D=; N=; fi
fails=0; warns=0
ok()      { printf '  %s✓%s %s\n' "$G" "$N" "$*"; }
warn()    { printf '  %s!%s %s\n' "$Y" "$N" "$*"; warns=$((warns + 1)); }
fail()    { printf '  %s✗%s %s\n' "$R" "$N" "$*"; fails=$((fails + 1)); }
info()    { printf '  %s·%s %s\n' "$D" "$N" "$*"; }
hint()    { printf '      %s→ %s%s\n' "$D" "$*" "$N"; }
section() { printf '\n%s%s%s\n' "$B" "$*" "$N"; }
has()     { command -v "$1" >/dev/null 2>&1; }

# Value of KEY in .env (last occurrence, surrounding quotes removed).
envval() { [ -f .env ] || return 0; sed -n "s/^$1=//p" .env | tail -n 1 | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'$/\1/"; }

# ver_ge A B: true when version A >= version B (numeric x.y.z).
ver_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -t. -k1,1n -k2,2n -k3,3n | head -n 1)" = "$2" ]; }

# A host TCP port already accepts connections.
port_busy() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

# ---------------------------------------------------------------------------
# Mode
# ---------------------------------------------------------------------------
if [ -f .env ]; then
  compose_file=$(envval COMPOSE_FILE)
  case "$compose_file" in *compose.prod.yaml*) mode_env=prod ;; *) mode_env=local ;; esac
  case "$compose_file" in *compose.db.yaml*) mode_db=container ;; *) mode_db=external ;; esac
else
  compose_file=""
  mode_env=${CHECK_ENV:-local}; mode_db=${CHECK_DB:-container}
fi

printf '%sPreflight check%s: %s, %s database%s\n' "$B" "$N" "$mode_env" "$mode_db" \
  "$([ -f .env ] || echo ' (no .env yet: host checks only)')"

# ---------------------------------------------------------------------------
section "Host"
# ---------------------------------------------------------------------------
info "$(uname -s) $(uname -m)"
if [ -f /etc.defaults/VERSION ]; then
  info "Synology DSM $(sed -n 's/^productversion="\(.*\)"/\1/p' /etc.defaults/VERSION)"
fi

for cmd in bash git make openssl sed gzip awk; do
  if has "$cmd"; then ok "$cmd"; else fail "$cmd not found"; fi
done
if has make && ! make --version 2>/dev/null | grep -q 'GNU Make'; then
  warn "make is not GNU make"; hint "the Makefile needs GNU make (3.81 or later)"
fi

docker_ok=0
if ! has docker; then
  fail "docker not found"; hint "install Docker (Desktop, Engine, or Container Manager on a Synology)"
else
  if docker_ver=$(docker version --format '{{.Server.Version}}' 2>/dev/null); then
    docker_ok=1
    if ver_ge "$docker_ver" 20.10; then ok "Docker Engine $docker_ver"
    else fail "Docker Engine $docker_ver is too old"; hint "20.10+ needed (host-gateway)"; fi
  elif docker info 2>&1 | grep -qi 'permission denied'; then
    fail "Docker: permission denied"; hint "run with sudo (Synology: sudo make check) or join the docker group"
  else
    fail "Docker daemon not reachable"; hint "start Docker Desktop / the docker service"
  fi
  if [ "$docker_ok" = 1 ]; then
    if compose_ver=$(docker compose version --short 2>/dev/null); then
      compose_ver=${compose_ver#v}
      if ver_ge "$compose_ver" 2.23.1; then ok "Docker Compose $compose_ver"
      else fail "Docker Compose $compose_ver is too old"; hint "2.23.1+ needed (inline configs)"; fi
    else
      fail "docker compose (v2 plugin) not found"
    fi
  fi
fi

free_kb=$(df -Pk . | awk 'NR==2 {print $4}')
free_gb=$((free_kb / 1024 / 1024))
if [ "$free_kb" -lt 1048576 ]; then fail "Disk: ${free_gb} GB free here"; hint "images need about 1 GB, plus uploads and dumps"
elif [ "$free_kb" -lt 5242880 ]; then warn "Disk: ${free_gb} GB free here (tight for uploads and dumps)"
else ok "Disk: ${free_gb} GB free"; fi

if [ "$docker_ok" = 1 ]; then
  mem=$(docker info --format '{{.MemTotal}}' 2>/dev/null || echo 0)
  mem_mb=$((mem / 1024 / 1024))
  if [ "$mem_mb" -lt 1024 ]; then warn "Memory available to Docker: ${mem_mb} MB"; hint "Directus + MariaDB need about 1 GB"
  else ok "Memory available to Docker: $((mem_mb / 1024)) GB"; fi
fi

if has node; then
  ok "Node $(node --version) (to build extensions)"
elif [ "$mode_env" = local ]; then
  warn "Node not found"; hint "not needed to run Directus (it ships its own); needed to build extensions"
else
  info "Node not installed: not needed in prod (Directus ships its own)"
fi

# ---------------------------------------------------------------------------
section "Project"
# ---------------------------------------------------------------------------
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
  ok "Git repository (branch $branch)"
  # Tracked files only, like make deploy (untracked files do not block a pull).
  if [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ]; then
    if [ "$mode_env" = prod ]; then warn "Uncommitted changes"; hint "make deploy refuses to run with local changes"
    else info "Uncommitted changes"; fi
  fi
  if upstream=$(git rev-parse --abbrev-ref '@{u}' 2>/dev/null); then ok "Tracks $upstream"
  elif [ "$mode_env" = prod ]; then warn "No upstream branch"; hint "make deploy runs git pull: clone the project from its remote"
  else info "No upstream branch yet (git push -u origin $branch)"; fi
else
  if [ "$mode_env" = prod ]; then fail "Not a git repository"; hint "clone the project from its remote: make deploy needs git"
  else warn "Not a git repository"; fi
fi

for dir in uploads extensions snapshots backups; do
  [ -d "$dir" ] || { fail "Missing directory $dir/"; continue; }
done
# Directus runs as uid 1000 and writes to bind-mounted uploads/, extensions/, snapshots/.
# Docker Desktop (macOS, Windows) maps ownership; Linux (VPS, Synology) does not.
if [ "$(uname -s)" = Linux ]; then
  bad_dirs=""
  for dir in uploads extensions snapshots; do
    [ -d "$dir" ] || continue
    owner=$(stat -c %u "$dir")
    perms=$(stat -c %a "$dir")
    if [ "$owner" != 1000 ] && [ "${perms: -1}" != 7 ] && [ "${perms: -1}" != 3 ]; then bad_dirs="$bad_dirs $dir"; fi
  done
  if [ -n "$bad_dirs" ]; then
    fail "Not writable by Directus (uid 1000):$bad_dirs"; hint "sudo chown -R 1000:1000$bad_dirs"
  else ok "uploads/, extensions/, snapshots/ writable by Directus (uid 1000)"; fi
else
  ok "Project directories present"
fi

if [ ! -f .env ]; then
  fail ".env not found"
  if [ "$mode_env" = prod ] && [ "$mode_db" = external ]; then hint "make init env=prod db=external"
  elif [ "$mode_env" = prod ]; then hint "make init env=prod"; else hint "make init"; fi
else
  ok ".env present"

  missing_files=""
  for f in $(echo "$compose_file" | tr ':' ' '); do [ -f "$f" ] || missing_files="$missing_files $f"; done
  if [ -z "$compose_file" ]; then fail "COMPOSE_FILE is not set in .env"
  elif [ -n "$missing_files" ]; then fail "COMPOSE_FILE lists missing files:$missing_files"
  elif [ "$mode_env" = local ] && [ "$mode_db" = external ]; then fail "Local mode needs compose.db.yaml in COMPOSE_FILE"
  else ok "COMPOSE_FILE=$compose_file"; fi

  if [ -n "${COMPOSE_FILE:-}" ] && [ "${COMPOSE_FILE}" != "$compose_file" ]; then
    warn "COMPOSE_FILE is exported in your shell and overrides .env"; hint "unset COMPOSE_FILE"
  fi

  placeholders=""
  for key in SECRET ADMIN_PASSWORD DB_PASSWORD; do
    v=$(envval "$key"); { [ -z "$v" ] || [ "$v" = change-me ]; } && placeholders="$placeholders $key"
  done
  if [ "$mode_db" = container ]; then
    v=$(envval DB_ROOT_PASSWORD); { [ -z "$v" ] || [ "$v" = change-me ]; } && placeholders="$placeholders DB_ROOT_PASSWORD"
  fi
  if [ -n "$placeholders" ]; then fail "Empty or placeholder values:$placeholders"; hint "make init generates them (delete .env first)"
  else ok "Secrets and passwords set"; fi
  secret=$(envval SECRET)
  [ "${#secret}" -ge 32 ] || [ "$secret" = change-me ] || warn "SECRET is short (${#secret} characters, 32+ recommended)"

  project=$(envval COMPOSE_PROJECT_NAME)
  if [ -z "$project" ]; then fail "COMPOSE_PROJECT_NAME is not set"
  else
    ok "Project name: $project"
    if [ "$docker_ok" = 1 ]; then
      other_dir=$(docker ps -a --filter "label=com.docker.compose.project=$project" \
        --format '{{.Label "com.docker.compose.project.working_dir"}}' | sort -u | grep -vx "$(pwd -P)" | grep -vx "$(pwd)" | head -n 1)
      if [ -n "$other_dir" ]; then
        fail "Project name '$project' already used by $other_dir"; hint "change COMPOSE_PROJECT_NAME: both would share containers and data"
        name_conflict=1
      fi
      if [ "$mode_db" = container ] && docker volume inspect "${project}_db_data" >/dev/null 2>&1; then
        info "Volume ${project}_db_data exists: data kept; DB passwords are those of its first start"
      fi
    fi
  fi

  public_url=$(envval PUBLIC_URL); directus_port=$(envval DIRECTUS_PORT); admin_email=$(envval ADMIN_EMAIL)
  if [ "$mode_env" = prod ]; then
    case "$public_url" in
      https://localhost*|https://127.*|http://*) warn "PUBLIC_URL=$public_url"; hint "prod: the public HTTPS URL, e.g. https://cms.example.com" ;;
      https://*) ok "PUBLIC_URL=$public_url" ;;
      *) fail "PUBLIC_URL is not set" ;;
    esac
    case "$admin_email" in *@example.com|"") warn "ADMIN_EMAIL=$admin_email"; hint "set a real address before the first start" ;; *) ok "ADMIN_EMAIL=$admin_email" ;; esac
  else
    if [ "$public_url" = "http://localhost:$directus_port" ]; then ok "PUBLIC_URL=$public_url"
    else warn "PUBLIC_URL=$public_url does not match DIRECTUS_PORT=$directus_port"; fi
  fi

  # Ports: free, unless this stack already uses them.
  running=""
  # With a name conflict, the running containers belong to the other project.
  [ "$docker_ok" = 1 ] && [ "$name_conflict" = 0 ] && running=$(docker compose ps --status running --services 2>/dev/null)
  ports="DIRECTUS_PORT"; [ "$mode_env" = local ] && ports="DIRECTUS_PORT DB_PORT_HOST"
  for key in $ports; do
    p=$(envval "$key"); [ -n "$p" ] || p=$([ "$key" = DIRECTUS_PORT ] && echo 8055 || echo 3306)
    svc=directus; [ "$key" = DB_PORT_HOST ] && svc=database
    if echo "$running" | grep -qx "$svc"; then ok "Port $p ($key) used by this stack"
    elif port_busy "$p"; then fail "Port $p ($key) already in use"; hint "free it or change $key in .env"
    else ok "Port $p ($key) free"; fi
  done

  if [ "$docker_ok" = 1 ]; then
    if err=$(docker compose config -q 2>&1); then ok "Compose configuration valid"
    else fail "Compose configuration invalid"; hint "$(echo "$err" | head -n 1)"; fi
  fi
fi

# ---------------------------------------------------------------------------
section "Database"
# ---------------------------------------------------------------------------
db_image_tag=$(sed -n 's/^ *image: *mariadb:\(.*\)$/\1/p' compose.db.yaml 2>/dev/null | head -n 1)

# Run SQL as the app user through the dbclient container; prints output, returns client status.
run_sql() {
  docker compose run --rm --no-deps -T dbclient sh -c \
    "mariadb -h\"\$DB_HOST\" -P\"\$DB_PORT\" -u\"\$DB_USER\" -N -B -e \"$1\" \"\$DB_DATABASE\"" 2>&1 \
    | grep -v -E '^ *(Container|Network|Volume) '
  return "${PIPESTATUS[0]}"
}

if [ "$mode_db" = container ]; then
  ok "Containerized MariaDB (mariadb:$db_image_tag), created on the first make up"
  if [ "$mode_env" = local ]; then
    info "Prod must run MariaDB $db_image_tag too (a dump from another version may not restore)"
  fi
  if [ -f .env ] && [ "$docker_ok" = 1 ] && echo "${running:-}" | grep -qx database; then
    if out=$(run_sql "SELECT VERSION();"); then ok "Running: $(echo "$out" | tail -n 1)"
    else fail "Running but not reachable as the app user"; hint "$(echo "$out" | grep -m1 ERROR)"; fi
  fi
elif [ ! -f .env ]; then
  info "Existing server: connection checked once .env is filled in"
else
  db_host=$(envval DB_HOST); db_port=$(envval DB_PORT); db_name=$(envval DB_DATABASE); db_user=$(envval DB_USER)
  if [ -z "$db_host" ] || [ "$db_host" = change-me ] || [ "$db_host" = database ]; then
    fail "DB_HOST is not set (${db_host:-empty})"; hint "the server host; host.docker.internal for a server on this machine"
  elif [ "$docker_ok" != 1 ]; then
    warn "Connection not checked (Docker unavailable)"
  else
    info "Server $db_host:$db_port, database $db_name, user $db_user"
    if out=$(run_sql "SELECT VERSION(); SHOW GRANTS; SELECT DEFAULT_COLLATION_NAME FROM information_schema.SCHEMATA WHERE SCHEMA_NAME=DATABASE(); SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND LEFT(TABLE_NAME, 9) = 'directus_'; SELECT COUNT(*) FROM information_schema.TABLES WHERE TABLE_SCHEMA=DATABASE() AND LEFT(TABLE_NAME, 9) <> 'directus_';"); then
      server_ver=$(echo "$out" | head -n 1)
      directus_tables=$(echo "$out" | tail -n 2 | head -n 1)
      other_tables=$(echo "$out" | tail -n 1)
      collation=$(echo "$out" | tail -n 3 | head -n 1)
      ok "Connected as $db_user: $server_ver"

      if echo "$out" | grep -E -q "GRANT ALL PRIVILEGES ON (\`$db_name\`|\*)\.\*"; then ok "All privileges on $db_name"
      else warn "The user may lack privileges"; hint "Directus needs ALL PRIVILEGES on $db_name (tables, migrations)"; fi

      ok "Database collation: $collation"
      if [ "$directus_tables" = 0 ]; then ok "Empty database: Directus installs on the first make up"
      else info "Existing Directus install ($directus_tables directus_* tables)"; fi
      if [ "$other_tables" != 0 ]; then
        warn "$other_tables table(s) not created by Directus in $db_name"; hint "a dedicated database is recommended"
      fi

      server_mm=$(echo "$server_ver" | sed -n 's/^\([0-9]*\.[0-9]*\).*/\1/p')
      if ! echo "$server_ver" | grep -qi mariadb; then
        warn "MySQL server ($server_ver): local dev runs MariaDB $db_image_tag"; hint "dumps between MySQL and MariaDB are not guaranteed to restore"
      elif [ -n "$db_image_tag" ] && [ "${db_image_tag%%-*}" != "$server_mm" ] && [ "${db_image_tag%.*}" != "$server_mm" ]; then
        warn "Server is MariaDB $server_mm, local dev uses mariadb:$db_image_tag"
        hint "set image: mariadb:$server_mm in compose.db.yaml, or a local dump will not restore here"
      else
        ok "Same MariaDB version as local dev ($server_mm)"
      fi
    else
      err=$(echo "$out" | grep -m1 -E 'ERROR' || echo "$out" | tail -n 1)
      fail "Cannot connect: $err"
      case "$err" in
        *1044*|*1049*) hint "the database does not exist or the user has no rights on it: make db-create, or create / grant it (phpMyAdmin, DBA)" ;;
        *1045*) hint "the user does not exist yet (make db-create), wrong DB_USER / DB_PASSWORD, or its host does not match the Docker network" ;;
        *1130*|*"not allowed"*) hint "the user's host must allow the Docker network ('172.%' or '%')" ;;
        *2002*|*2003*|*2005*|*2013*|*"Can't connect"*|*"Unknown server host"*)
          hint "check DB_HOST / DB_PORT, that the server accepts TCP connections, and the firewall" ;;
      esac
    fi
  fi
fi

# ---------------------------------------------------------------------------
section "Summary"
# ---------------------------------------------------------------------------
if [ "$fails" -gt 0 ]; then
  printf '  %s%d failed%s, %d warning(s)\n' "$R" "$fails" "$N" "$warns"; exit 1
elif [ "$warns" -gt 0 ]; then
  printf '  %sReady%s, with %d warning(s)\n' "$G" "$N" "$warns"
else
  printf '  %sReady%s\n' "$G" "$N"
fi
