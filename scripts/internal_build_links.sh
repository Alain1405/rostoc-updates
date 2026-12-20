#!/usr/bin/env bash
# Time-limited download links for the internal staff build (0.4.14 item 40).
#
# The release run uploads the internal app privately to Spaces under
# internal/v<version>/ and prints no link, because a public repository's run
# summary is public. Run this on a machine that holds the Spaces keys, then
# hand the links to staff directly.
#
# Usage: scripts/internal_build_links.sh <version> [hours]
#   hours: how long each link works, default 72, at most 168 (seven days,
#          the longest a presigned link may live).
# Needs: aws CLI, AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, SPACES_BUCKET,
#        SPACES_ENDPOINT (the same values the build uses).
# DRY_RUN=1 lists the objects without making links.

set -euo pipefail

version=${1:?Usage: $0 <version> [hours]}
hours=${2:-72}
version=${version#v}

if ! [[ "$hours" =~ ^[0-9]+$ ]] || (( hours < 1 || hours > 168 )); then
  echo "hours must be a whole number from 1 to 168" >&2
  exit 2
fi
: "${SPACES_BUCKET:?SPACES_BUCKET is required}"
: "${SPACES_ENDPOINT:?SPACES_ENDPOINT is required}"

prefix="internal/v${version}/"
keys=$(aws s3api list-objects-v2 \
  --endpoint-url "$SPACES_ENDPOINT" \
  --bucket "$SPACES_BUCKET" \
  --prefix "$prefix" \
  --query 'Contents[].Key' \
  --output text)

if [[ -z "$keys" || "$keys" == "None" ]]; then
  echo "No internal build under ${prefix}" >&2
  exit 1
fi

found=0
for key in $keys; do
  case "$key" in
    *.dmg|*.msi|*.AppImage) ;;
    *) continue ;;
  esac
  found=$((found + 1))
  if [[ "${DRY_RUN:-0}" == "1" ]]; then
    echo "$key"
    continue
  fi
  url=$(aws s3 presign "s3://${SPACES_BUCKET}/${key}" \
    --endpoint-url "$SPACES_ENDPOINT" \
    --expires-in $((hours * 3600)))
  echo "${key##*/}"
  echo "  $url"
done

if (( found == 0 )); then
  echo "No installer (.dmg, .msi, .AppImage) under ${prefix}" >&2
  exit 1
fi
if [[ "${DRY_RUN:-0}" != "1" ]]; then
  echo "Links work for ${hours} hours." >&2
fi
