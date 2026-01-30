#!/usr/bin/env bash
# Installs the Ralph Loop codex into ~/.codex/hooks for quick access.

set -euo pipefail

HOOKS_DIR="${HOME}/.codex/hooks"

mkdir -p "$HOOKS_DIR"
cp ralph-loop.sh "$HOOKS_DIR/"
cp ralph-loop.prompt.md "$HOOKS_DIR/"
cp healthcheck.sh "$HOOKS_DIR/"
cp start.sh "$HOOKS_DIR/"
chmod +x "$HOOKS_DIR"/ralph-loop.sh "$HOOKS_DIR"/healthcheck.sh "$HOOKS_DIR"/start.sh

echo "Installed loop and helpers into $HOOKS_DIR."
