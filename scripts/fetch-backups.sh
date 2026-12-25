#!/usr/bin/env bash
# copies the server's backups into backups/ on this computer (ignored by Git)
set -euo pipefail
umask 077

host=${1:-app-lab}
cd "$(dirname "$0")/.."

mkdir -p backups
ssh "$host" 'sudo tar -C /var/backups/secure-app-deploy -cf - .' | tar -C backups -xf -
ls -lh backups
