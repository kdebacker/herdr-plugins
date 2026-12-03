#!/usr/bin/env bash
# install-shims.sh — copy the scripts that config.toml and ~/.zshrc refer to
# into the plugin's state directory, so their paths don't change when the
# plugin is installed or updated from GitHub (each install gets a new
# directory). Runs at herdr startup, before each pick, and from the
# herdr-ctx.setup action.
set -euo pipefail
src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dest="${HERDR_PLUGIN_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/herdr/plugins/herdr-ctx}/bin"
mkdir -p "$dest"
for f in lib.sh status.sh shell.zsh; do
  # Copy then rename, so the tab bar or a new shell never reads a half-written file.
  cmp -s "$src/$f" "$dest/$f" 2>/dev/null && continue
  cp "$src/$f" "$dest/.$f.tmp" && mv -f "$dest/.$f.tmp" "$dest/$f"
done
[ "${HERDR_PLUGIN_ACTION_ID:-}" = setup ] && printf 'herdr-ctx: scripts installed in %s\n' "$dest"
exit 0
