#!/usr/bin/env bash
# sends one alert when the app goes down and one when it's back
set -euo pipefail

state=/var/lib/secure-app-alert
site=$(sed -n 's/^SITE_ADDRESS=//p' /etc/secure-app-deploy/app.env)
webhook=$(cat /etc/secure-app-deploy/webhook)
status=$(cat "$state/status" 2>/dev/null || echo up)
fails=$(cat "$state/fails" 2>/dev/null || echo 0)

# a new server has nothing to check until its first deploy
if [ ! -e /var/lib/secure-app-deploy/deployed ]; then
  exit 0
fi

# if sending fails, the status isn't updated, so the next run tries again
send() {
  printf 'url = "%s"\n' "$webhook" |
    curl -fsS --max-time 10 -o /dev/null -K - -H "Title: $1" -d "$2"
  echo "sent: $1"
}

if curl -fsk --max-time 5 --resolve "$site:443:127.0.0.1" -o /dev/null "https://$site/healthcheck"; then
  echo 0 > "$state/fails"
  if [ "$status" = down ]; then
    send "$site is back" "Working again. It was down since $(cat "$state/since")."
    echo up > "$state/status"
  fi
  exit 0
fi

fails=$((fails + 1))
echo "$fails" > "$state/fails"
if [ "$fails" -eq 1 ]; then
  date -u '+%H:%M UTC' > "$state/since"
fi

# 3 failed checks in a row, so a restart or rollback doesn't wake anyone up
if [ "$status" = up ] && [ "$fails" -ge 3 ]; then
  send "$site is down" "No healthy answer since $(cat "$state/since")."
  echo down > "$state/status"
fi
