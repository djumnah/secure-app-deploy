#!/usr/bin/env bash
# usage: backup-db [name]   saves the database, then removes backups older than 7 days
set -euo pipefail
umask 077

dir=/var/backups/secure-app-deploy
compose=(docker compose --env-file /etc/secure-app-deploy/app.env -f /opt/secure-app-deploy/app/compose.yml)
file="$dir/${1:-miniflux}-$(date +%Y%m%d-%H%M%S).dump"
trap 'rm -f "$file.part"' EXIT

"${compose[@]}" exec -T db pg_dump -U miniflux -Fc miniflux > "$file.part"

# only a readable file with the users table in it counts as a backup
"${compose[@]}" exec -T db pg_restore --list < "$file.part" | grep "TABLE DATA public users " > /dev/null
mv --no-clobber "$file.part" "$file"
echo "saved $(basename "$file") ($(du -h "$file" | cut -f1))"

# only reached after a good backup, so the last one is never deleted
find "$dir" -name '*.dump' -mtime +6 -print -delete
