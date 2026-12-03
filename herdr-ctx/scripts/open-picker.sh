#!/usr/bin/env bash
# open-picker.sh <entrypoint> — action handler: open a picker popup for the invoking pane.
#   entrypoint: picker  (the pane id in herdr-plugin.toml)
set -euo pipefail
herdr="${HERDR_BIN_PATH:-herdr}"
entrypoint="${1:?usage: open-picker.sh <entrypoint>}"

# Keep the fixed-path copies of status.sh/shell.zsh current (best effort).
bash "$(dirname "${BASH_SOURCE[0]}")/install-shims.sh" || true

# Resolve the target pane: action context first, then the current pane.
pane="${HERDR_PANE_ID:-}"
if [ -z "$pane" ]; then
  pane="$("$herdr" pane current | jq -r '.result.pane.pane_id // empty')"
fi
[ -n "$pane" ] || { echo "$HERDR_PLUGIN_ID: no target pane" >&2; exit 1; }

# Prefer the pane's foreground cwd (where the shell actually is).
cwd="$("$herdr" pane get "$pane" | jq -r '.result.pane.foreground_cwd // .result.pane.cwd // empty')"
[ -n "$cwd" ] || cwd="$HOME"

exec "$herdr" plugin pane open \
  --plugin "$HERDR_PLUGIN_ID" --entrypoint "$entrypoint" \
  --cwd "$cwd" \
  --env "HERDR_TARGET_PANE=$pane"
