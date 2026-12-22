#!/usr/bin/env bash
# Validate that the release tag's version matches tauri.conf.json's version.
#
# The tag belongs to the private repository. A release arrives here as a
# repository_dispatch, so GITHUB_REF is this repository's own branch and never
# the tag; build-prep derives RELEASE_VERSION from the ref being built.
set -euo pipefail

VERSION=$(jq -r '.version' src-tauri/tauri.conf.json)
TAG_VERSION="${RELEASE_VERSION:-}"

if [[ "$TAG_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+ ]]; then
  echo "[INFO] Tag version: $TAG_VERSION"
  echo "[INFO] Code version: $VERSION"

  if [ "$TAG_VERSION" != "$VERSION" ]; then
    echo "::error::Version mismatch! Tag is v$TAG_VERSION but tauri.conf.json has $VERSION"
    exit 1
  fi
  echo "[INFO] ✅ Version validation passed"
else
  echo "::warning::Not a version tag, skipping validation"
fi
