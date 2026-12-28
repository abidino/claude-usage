#!/usr/bin/env bash
# Prepares a release: scripts/release.sh 1.2.0
# Writes VERSION, checks CHANGELOG.md has a "## [1.2.0]" section, commits and tags v1.2.0.
# Pushing the tag (printed at the end) starts the release workflow on GitHub.
set -euo pipefail
cd "$(dirname "$0")/.."

V="${1:?usage: scripts/release.sh <version>, e.g. 1.2.0}"
V="${V#v}"
[[ "$V" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "version must look like 1.2.0"; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "commit or stash your changes first"; exit 1; }
git rev-parse "v$V" >/dev/null 2>&1 && { echo "tag v$V already exists"; exit 1; }
grep -qE "^## \[?$V\]?" CHANGELOG.md || { echo "add a '## [$V] - $(date +%F)' section to CHANGELOG.md first"; exit 1; }

echo "$V" > VERSION
if ! git diff --quiet VERSION; then
  git add VERSION
  git commit -m "Release $V"
fi
git tag -a "v$V" -m "Claude Usage $V"
echo
echo "Tagged v$V. Publish it with:"
echo "  git push origin main v$V"
