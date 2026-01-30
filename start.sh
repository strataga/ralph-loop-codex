#!/usr/bin/env bash
# Simple launcher with logging.
# Usage: LOG_FILE=/tmp/ralph-loop.log ./start.sh /path/to/workspace [prompt_file]

set -euo pipefail

LOG_FILE="${LOG_FILE:-/tmp/ralph-loop.log}"

if [[ $# -lt 1 ]]; then
  echo "usage: LOG_FILE=/tmp/ralph-loop.log $0 /path/to/workspace [prompt_file]" >&2
  exit 1
fi

WORKDIR="$1"
PROMPT="${2:-$HOME/.codex/hooks/ralph-loop.prompt.md}"

mkdir -p "$(dirname "$LOG_FILE")"
nohup "$(dirname "$0")/ralph-loop.sh" "$WORKDIR" "$PROMPT" >"$LOG_FILE" 2>&1 &
echo "started ralph-loop -> $LOG_FILE (pid $!)"
