#!/usr/bin/env bash
# Healthcheck for Ralph Loop / Codex exec
# Exit 0 if a codex exec process is running; 1 otherwise.

set -euo pipefail

# Optional: restrict to a workspace path substring
MATCH="${1:-}"

if [[ -z "$MATCH" ]]; then
  pgrep -f "codex exec" >/dev/null 2>&1 && exit 0 || exit 1
else
  pgrep -f "codex exec.*${MATCH}" >/dev/null 2>&1 && exit 0 || exit 1
fi
