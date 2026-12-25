#!/usr/bin/env bash
# usage: scripts/lynis-scan.sh before|after
set -euo pipefail

stage=${1:?usage: lynis-scan.sh before|after}
host=${2:-app-lab}
cd "$(dirname "$0")/.."

full="reports/full/lynis-$stage.dat"
summary="reports/lynis-$stage.txt"

if [ -e "$summary" ]; then
  echo "$summary already exists, not overwriting it" >&2
  exit 1
fi

mkdir -p reports/full
ssh "$host" 'sudo rm -f /var/log/lynis-report.dat &&
  cd /opt/lynis && sudo ./lynis audit system --quick --no-colors >/dev/null &&
  sudo cat /var/log/lynis-report.dat' > "$full"

# leave out hostname, IPs and package lists
grep -E '^(report_datetime_start|lynis_version|os_fullname|lynis_tests_done|hardening_index|warning\[\]|suggestion\[\])=' \
  "$full" > "$summary"

grep '^hardening_index=' "$summary"
