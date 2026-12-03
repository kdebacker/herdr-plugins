#!/usr/bin/env bash
# status.sh — tab bar status entry: the focused workspace's context, e.g.
# "kube-prod · eu-west-1", or "kube-prod · eu-west-1 · expired" once the
# exported credentials have expired. Prints nothing without a context.
# Use the copy that install-shims.sh keeps at a fixed path, in config.toml:
#   { type = "command", command = "bash ~/.local/state/herdr/plugins/herdr-ctx/bin/status.sh", interval_seconds = 2 }
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
pane="${HERDR_PANE_ID:-}"
if [ -z "$pane" ]; then
  pane="$("${HERDR_BIN_PATH:-herdr}" pane current 2>/dev/null | jq -r '.result.pane.pane_id // empty')"
fi
[ -n "$pane" ] || exit 0
file="$(ctx_ws_file "$(ctx_pane_ws "$pane")")"
[ -r "$file" ] || exit 0
IFS=$'\t' read -r name _ region _ _ expiration kind <"$file"
[ -n "$name" ] || exit 0
out="$name"
[ "$kind" = ocp ] && out+=" · ocp"
[ -n "$region" ] && [ "$region" != - ] && out+=" · $region"
if [ -n "$expiration" ] && [ "$expiration" != - ]; then
  exp_s="$(date -d "$expiration" +%s 2>/dev/null)"
  [ -n "$exp_s" ] && [ "$exp_s" -le "$(date +%s)" ] && out+=" · expired"
fi
printf '%s\n' "$out"
