#!/usr/bin/env bash
# Delete this run's installer artifacts once the run is done with them.
#
# The repository is public, so any signed-in GitHub user can download an
# Actions artifact while it exists. Two artifacts carry installers and are read
# only inside the run that made them: rostoc-updates-<channel>-<platform>-<arch>
# (publish.yml builds the manifest from them) and windows-msi-for-smoke-<run>
# (the Windows update smoke installs it). The last job of build-and-publish.yml
# runs this script once the run has finished with them: both channels published,
# or the update smoke passed on a CI run (decision 41, ruled 2026-12-20). After a
# failure they stay, so the failed jobs can be re-run, until that re-run succeeds
# or their one-day retention ends.
#
# Needs: GH_TOKEN with actions: write, GITHUB_REPOSITORY, RUN_ID.
# DRY_RUN=1 lists what it would delete and deletes nothing.

set -euo pipefail

: "${GITHUB_REPOSITORY:?GITHUB_REPOSITORY is required}"
: "${RUN_ID:?RUN_ID is required}"

PATTERN='^(rostoc-updates-|windows-msi-for-smoke-)'

# One line per artifact: "<id> <name>". --paginate walks every page.
listing=$(gh api --paginate \
  "repos/${GITHUB_REPOSITORY}/actions/runs/${RUN_ID}/artifacts?per_page=100" \
  --jq '.artifacts[] | "\(.id) \(.name)"')

deleted=0
failed=0
while read -r id name; do
  [ -n "${id:-}" ] || continue
  if ! [[ "$name" =~ $PATTERN ]]; then
    continue
  fi
  if [ "${DRY_RUN:-0}" = "1" ]; then
    echo "would delete ${name} (${id})"
    deleted=$((deleted + 1))
    continue
  fi
  if gh api -X DELETE "repos/${GITHUB_REPOSITORY}/actions/artifacts/${id}" >/dev/null; then
    echo "deleted ${name} (${id})"
    deleted=$((deleted + 1))
  else
    echo "::warning::could not delete ${name} (${id})"
    failed=$((failed + 1))
  fi
done <<<"$listing"

summary="Installer artifacts deleted at the end of the run: ${deleted}"
if [ "$failed" -gt 0 ]; then
  summary="${summary}; ${failed} could not be deleted (see the job log)"
fi
echo "$summary"
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  echo "$summary" >>"$GITHUB_STEP_SUMMARY"
fi

# A failed delete leaves an installer public until its one-day retention ends;
# fail the job so it is seen, without touching the release's own result.
[ "$failed" -eq 0 ]
