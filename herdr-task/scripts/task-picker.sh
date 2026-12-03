#!/usr/bin/env bash
# task-picker.sh — popup: fuzzy-pick a Taskfile task, then run it in a split
# below the target pane. The last task run in this Taskfile is listed first.
set -uo pipefail
herdr="${HERDR_BIN_PATH:-herdr}"
target="${HERDR_TARGET_PANE:-}"

fail() { printf 'herdr-task: %s\n\nPress any key to close.' "$1"; read -rsn1; exit 1; }

command -v task >/dev/null || fail "'task' not found on PATH"
command -v fzf  >/dev/null || fail "'fzf' not found on PATH"
command -v jq   >/dev/null || fail "'jq' not found on PATH"
[ -n "$target" ] || fail "no target pane"

if ! json="$(task --list-all --json 2>&1)"; then
  fail "no Taskfile found in $PWD"
fi

# shellcheck source=picker-ui.sh
. "$HERDR_PLUGIN_ROOT/scripts/picker-ui.sh"

# The last task run is remembered per Taskfile (task reports the root
# Taskfile's path as "location"), so it can be listed first.
state_dir="${HERDR_TASK_STATE_DIR:-${HERDR_PLUGIN_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/herdr/plugins/herdr-task}}"
taskfile="$(printf '%s' "$json" | jq -r '.location // empty')"
last_file="$state_dir/last-task/$(printf '%s' "${taskfile:-$PWD}" | md5sum | cut -c1-32)"
last="$(head -n1 "$last_file" 2>/dev/null)"

# Rows: "<name>\t<mark> <padded name>\t<desc>" — searches the name, returns
# field 1. The last task run comes first (so Enter reruns it), marked "↺".
# Descriptions get the dim attribute, so they are muted in the list and stay
# readable on the highlighted row.
selected="$(printf '%s' "$json" | jq -r '.tasks[] | "\(.name)\t\(.desc // "")"' \
  | awk -F'\t' -v last="$last" '
      { name[NR] = $1; desc[NR] = $2; if (length($1) > w) w = length($1) }
      function row(i, mark) {
        printf "%s\t%s %-*s   \t\033[2m%s\033[0m\n", name[i], mark, w, name[i], desc[i]
      }
      END { for (i = 1; i <= NR; i++) if (name[i] == last) row(i, "↺")
            for (i = 1; i <= NR; i++) if (name[i] != last) row(i, " ") }' \
  | picker_fzf tasks "${PWD/#$HOME/\~}")"
[ -n "$selected" ] || exit 0

mkdir -p "${last_file%/*}" && printf '%s\n%s\n' "$selected" "${taskfile:-$PWD}" >"$last_file"

# Quote names that contain shell-special characters.
case "$selected" in
  *[!A-Za-z0-9:_./-]*) cmd="task '${selected//\'/\'\\\'\'}'" ;;
  *)                   cmd="task $selected" ;;
esac

# Always run in a new split below the invoking pane.
new="$("$herdr" pane split --pane "$target" --direction down --cwd "$PWD" --focus \
  | jq -r '.result.pane.pane_id // empty')"
[ -n "$new" ] || fail "could not open a pane to run: $cmd"
"$herdr" pane run "$new" "$cmd" >/dev/null
