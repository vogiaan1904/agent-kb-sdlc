#!/usr/bin/env bash
# Commit and push whatever Claude copied into this repo from the claude.ai project.
# Usage: scripts/sync.sh "commit message"
set -euo pipefail
cd "$(dirname "$0")/.."
msg="${1:-Sync from Claude project}"
git add -A
if git diff --cached --quiet; then
  echo "Nothing changed; nothing to push."
  exit 0
fi
git commit -m "$msg"
git push origin HEAD
