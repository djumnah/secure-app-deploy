#!/usr/bin/env bash
# fails if an image has a critical vulnerability that already has a fix
set -euo pipefail

trivy=${TRIVY:-trivy}
cd "$(dirname "$0")/.."

images=$(sed -n 's/^ *image: *//p' app/compose.yml)
if [ -z "$images" ]; then
  echo "no images found in app/compose.yml" >&2
  exit 1
fi

failed=0
for image in $images; do
  echo "== $image"
  "$trivy" image --scanners vuln --severity CRITICAL --ignore-unfixed --exit-code 1 \
    --ignorefile .trivyignore.yaml "$image" || failed=1
done
exit "$failed"
