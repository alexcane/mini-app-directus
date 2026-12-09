#!/bin/sh
# Runs inside the dbclient container, fed on stdin by `make db-create`.
# Creates the Directus database and its user on an existing MySQL/MariaDB server
# when they do not exist yet. Idempotent: existing objects are left untouched.
#
# Env (from compose.yaml / make): DB_HOST DB_PORT DB_DATABASE DB_USER APP_DB_PASSWORD
#   ADMIN_USER   server account allowed to create databases and users
#   MYSQL_PWD    its password (typed at the prompt, never stored)
#   DB_USER_HOST host part of the app account ('%' by default)
set -eu

: "${DB_HOST:?}" "${DB_PORT:?}" "${DB_DATABASE:?}" "${DB_USER:?}" "${APP_DB_PASSWORD:?}" "${ADMIN_USER:?}"
DB_USER_HOST="${DB_USER_HOST:-%}"

for v in "$DB_DATABASE" "$DB_USER"; do
  case "$v" in
    *[!A-Za-z0-9_]*) echo "DB_DATABASE and DB_USER may only contain letters, digits and _ (got '$v')." >&2; exit 1 ;;
  esac
done

# Escape a value for a single-quoted SQL string literal.
sql_str() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e "s/'/\\\\'/g"; }

user_host=$(sql_str "$DB_USER_HOST")
admin() { mariadb -h"$DB_HOST" -P"$DB_PORT" -u"$ADMIN_USER" -N -B "$@"; }

echo "Connecting to $DB_HOST:$DB_PORT as $ADMIN_USER..."
admin -e "SELECT VERSION();" | sed 's/^/Server version: /'

db_exists=$(admin -e "SELECT COUNT(*) FROM information_schema.SCHEMATA WHERE SCHEMA_NAME='$DB_DATABASE';")
user_exists=$(admin -e "SELECT COUNT(*) FROM mysql.user WHERE User='$DB_USER' AND Host='$user_host';")

admin <<SQL
CREATE DATABASE IF NOT EXISTS \`$DB_DATABASE\` CHARACTER SET utf8mb4;
CREATE USER IF NOT EXISTS '$DB_USER'@'$user_host' IDENTIFIED BY '$(sql_str "$APP_DB_PASSWORD")';
GRANT ALL PRIVILEGES ON \`$DB_DATABASE\`.* TO '$DB_USER'@'$user_host';
SQL

[ "$db_exists" = "0" ] && echo "Database '$DB_DATABASE' created." || echo "Database '$DB_DATABASE' already existed: kept as is."
if [ "$user_exists" = "0" ]; then
  echo "User '$DB_USER'@'$DB_USER_HOST' created with DB_PASSWORD from .env."
else
  echo "User '$DB_USER'@'$DB_USER_HOST' already existed: password NOT changed (DB_PASSWORD in .env must match it)."
fi

# Check the credentials Directus will use.
if MYSQL_PWD="$APP_DB_PASSWORD" mariadb -h"$DB_HOST" -P"$DB_PORT" -u"$DB_USER" -e "SELECT 1;" "$DB_DATABASE" >/dev/null 2>&1; then
  echo "OK: Directus can connect with the .env credentials."
else
  echo "FAILED: cannot connect as '$DB_USER' with DB_PASSWORD from .env." >&2
  exit 1
fi
