#!/usr/bin/env bash
# Ralph Wiggum Loop for Codex (autonomous/headless)
# Usage: ~/.codex/hooks/ralph-loop.sh [workdir] [prompt_file]
# Defaults: workdir=$PWD, prompt_file=~/.codex/hooks/ralph-loop.prompt.md
# Env: APPROVAL_POLICY (default: never), SLEEP_SECONDS (default: 5), CODEX_BIN (default: codex)

set -euo pipefail

WORKDIR="${1:-$PWD}"
PROMPT="${2:-$HOME/.codex/hooks/ralph-loop.prompt.md}"
APPROVAL_POLICY="${APPROVAL_POLICY:-never}"
SLEEP_SECONDS="${SLEEP_SECONDS:-5}"
CODEX_BIN="${CODEX_BIN:-codex}"
# Optional pretty output (requires jq): set PRETTY_OUTPUT=1 and BEAD_TAG=jason-ejc
PRETTY_OUTPUT="${PRETTY_OUTPUT:-1}"
BEAD_TAG="${BEAD_TAG:-}"
# Optional color output (default on, requires terminal)
COLOR_OUTPUT="${COLOR_OUTPUT:-1}"
USE_COLORS=0
COLOR_RESET="\033[0m"
declare -A COLOR_MAP=()
color_line() {
  local line="$1"
  local temp="${line#*] }"
  local kind="${temp#*[}"
  kind="${kind%%]*}"
  local color="${COLOR_MAP[$kind]:-$COLOR_RESET}"
  printf '%b%s%b\n' "$color" "$line" "$COLOR_RESET"
}
if [[ "$COLOR_OUTPUT" == "1" && -t 1 ]]; then
  USE_COLORS=1
  if command -v tput >/dev/null 2>&1; then
    COLOR_RESET="$(tput sgr0)"
  fi
  COLOR_MAP=(
    ["command_execution"]="\033[1;36m"
    ["agent_message"]="\033[1;32m"
    ["reasoning"]="\033[1;35m"
    ["status"]="\033[1;32m"
    ["thread.started"]="\033[1;33m"
    ["thread.completed"]="\033[1;33m"
    ["item.started"]="\033[1;33m"
    ["item.completed"]="\033[1;37m"
    ["turn.started"]="\033[1;36m"
    ["turn.completed"]="\033[1;32m"
    ["plan"]="\033[1;33m"
    ["event"]="\033[1;34m"
  )
fi

if ! command -v "$CODEX_BIN" >/dev/null 2>&1; then
  echo "[ralph-loop] codex binary not found (CODEX_BIN=$CODEX_BIN)" >&2
  exit 1
fi

if [[ ! -f "$PROMPT" ]]; then
  echo "[ralph-loop] prompt file missing: $PROMPT" >&2
  exit 1
fi

echo "[ralph-loop] starting: workdir=$WORKDIR prompt=$PROMPT approval=$APPROVAL_POLICY sleep=${SLEEP_SECONDS}s bin=$CODEX_BIN"
if [[ -z "$BEAD_TAG" ]]; then
  if command -v bd >/dev/null 2>&1; then
    BEAD_TAG="$(bd ready --json 2>/dev/null | jq -r '.[] | select(.status=="in_progress") | .id' | head -n1)"
    if [[ -z "$BEAD_TAG" ]]; then
      BEAD_TAG="$(bd ready --json 2>/dev/null | jq -r '.[0].id' 2>/dev/null)"
    fi
  fi
  BEAD_TAG="${BEAD_TAG:-bead?}"
fi
FEATURE_TITLE=""
if command -v bd >/dev/null 2>&1; then
  FEATURE_TITLE="$(bd show "$BEAD_TAG" --json 2>/dev/null | jq -r '.title' 2>/dev/null || true)"
fi
PREFIX="[${BEAD_TAG}${FEATURE_TITLE:+|$FEATURE_TITLE}]"
echo "$PREFIX boot $(date --iso-8601=seconds)"

generate_bead_context() {
  if ! command -v bd >/dev/null 2>&1; then
    return
  fi
  if ! command -v jq >/dev/null 2>&1; then
    return
  fi
  local bead_json
  bead_json="$(bd ready --json 2>/dev/null || true)"
  if [[ -z "$bead_json" ]] || [[ "$bead_json" == "[]" ]]; then
    return
  fi
  local bead
  bead="$(printf '%s' "$bead_json" | jq -c '
    def sort_priority: sort_by(.priority, .created_at);
    (map(select(.status == "in_progress")) | sort_priority) as $active |
    (if ($active | length) > 0 then $active[0]
     else (map(select(.status != "done")) | sort_priority | .[0])
     end)' 2>/dev/null || true)"
  if [[ -z "$bead" || "$bead" == "null" ]]; then
    return
  fi
  local id title desc type priority labels combo
  id="$(jq -r '.id // empty' <<< "$bead")"
  title="$(jq -r '.title // empty' <<< "$bead")"
  desc="$(jq -r '.description // empty' <<< "$bead")"
  combo="$(jq -r '[.labels[]?] | join(", ")' <<< "$bead")"
  type="$(jq -r '.issue_type // empty' <<< "$bead")"
  priority="$(jq -r '.priority // empty' <<< "$bead")"
  cat <<EOF
Active bead: ${id:-unknown} — ${title:-(untitled)} [type=${type:-?} priority=${priority:-?}]
Description: ${desc:-(no description)} 
Labels: ${combo:-none}
Use the bead instructions above to determine which files need code, doc, or config changes and implement them directly.
After each change, mention the files touched and how the update moves the bead forward.
EOF
}

PROMPT_TEXT="$(cat "$PROMPT")"
BEAD_CONTEXT="$(generate_bead_context)"
if [[ -n "$BEAD_CONTEXT" ]]; then
  PROMPT_TEXT="$BEAD_CONTEXT\n$PROMPT_TEXT"
fi

while true; do
  set +e
  if [[ "$PRETTY_OUTPUT" == "1" && "$(command -v jq)" ]]; then
    "$CODEX_BIN" exec \
      --json \
      -C "$WORKDIR" \
      --skip-git-repo-check \
      --dangerously-bypass-approvals-and-sandbox \
      "$PROMPT_TEXT" \
    | stdbuf -oL -eL jq -r --arg bead "$BEAD_TAG" '
        . as $e |
        (.item.type // .type // "event") as $kind |
        (.item.status // .status // "") as $status |
        (.item.exit_code // .exit_code) as $exit |
        (
          # prefer human text
          .item.message // .item.text // .data.message // .message // .data.text // .text // .data.summary // .summary //
          .item.command // .data.command // .data.plan // .data.title // .data.step // .data.kind // .raw // ""
        ) as $msg |
        ($msg | tostring | gsub("[\\r\\n]+"; " ") | gsub("\\s+"; " ") | ltrimstr(" ") | rtrimstr(" ")) as $clean |
        (if ($clean|length) > 0 then $clean
         elif .item then (.item | tojson | .[0:200])
         elif .data then (.data | tojson | .[0:200])
         else $kind
         end) as $final |
        "[\($bead | if .=="" then "bead?" else . end)] [\($kind)]" +
        (if ($status|tostring|length)>0 then " " + ($status|tostring) else "" end) +
        (if ($exit|tostring|length)>0 then " exit=" + ($exit|tostring) else "" end) +
        " " + $final
      ' || echo "[${PREFIX}] (stream) decoder-error"
  else
    "$CODEX_BIN" exec \
      -C "$WORKDIR" \
      --skip-git-repo-check \
      --dangerously-bypass-approvals-and-sandbox \
      "$PROMPT_TEXT"
  fi
  status=$?
  set -e

  sleep "$SLEEP_SECONDS"
done
