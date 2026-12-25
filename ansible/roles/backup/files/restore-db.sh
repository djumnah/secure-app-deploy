#!/usr/bin/env bash
# usage: restore-db latest | restore-db /path/to/file.dump
set -euo pipefail

dir=/var/backups/secure-app-deploy
compose=(docker compose --env-file /etc/secure-app-deploy/app.env -f /opt/secure-app-deploy/app/compose.yml)

file=${1:?usage: restore-db latest or restore-db FILE}
if [ "$file" = latest ]; then
  file=$(find "$dir" -name 'miniflux-*.dump' | sort | tail -n 1)
fi
if [ ! -s "$file" ]; then
  echo "no backup found" >&2
  exit 1
fi

if ! "${compose[@]}" exec -T db pg_restore --list < "$file" | grep "TABLE DATA public users " > /dev/null; then
  echo "$file is damaged or not a backup of this app, nothing changed" >&2
  exit 1
fi

sql() {
  "${compose[@]}" exec -T db psql -U miniflux -d postgres -q -v ON_ERROR_STOP=1 -c "$1"
}

start_app() {
  "${compose[@]}" up -d --wait --wait-timeout 120 miniflux
}

echo "This replaces the current data with $(basename "$file")."
read -rp "Type restore to continue: " answer
if [ "$answer" != restore ]; then
  echo "cancelled, nothing changed"
  exit 1
fi

# wait for a running deploy, and keep new ones out
exec 9>/var/lib/secure-app-deploy/lock
flock 9

echo "1/3 saving the current data first"
/usr/local/sbin/backup-db before-restore

echo "2/3 loading the backup next to the live database"
sql "DROP DATABASE IF EXISTS miniflux_restore"
sql "CREATE DATABASE miniflux_restore"
"${compose[@]}" exec -T db pg_restore -U miniflux -d miniflux_restore --exit-on-error < "$file"

echo "3/3 switching over"
"${compose[@]}" stop miniflux
sql "DROP DATABASE IF EXISTS miniflux_old"
sql "ALTER DATABASE miniflux RENAME TO miniflux_old"
sql "ALTER DATABASE miniflux_restore RENAME TO miniflux"

if start_app; then
  sql "DROP DATABASE miniflux_old"
  echo "restored $(basename "$file")"
else
  echo "the app didn't start, putting the old data back" >&2
  "${compose[@]}" stop miniflux
  sql "ALTER DATABASE miniflux RENAME TO miniflux_restore"
  sql "ALTER DATABASE miniflux_old RENAME TO miniflux"
  start_app
  exit 1
fi
