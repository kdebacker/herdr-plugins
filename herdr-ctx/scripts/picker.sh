#!/usr/bin/env bash
# picker.sh — popup: fuzzy-pick a context, prepare it, and record it for the
# invoking pane's workspace. Shells load it themselves through shell.zsh
# (sourced from ~/.zshrc) before their next command; nothing is typed into panes.
set -uo pipefail
herdr="${HERDR_BIN_PATH:-herdr}"
target="${HERDR_TARGET_PANE:-}"
# shellcheck source=lib.sh
. "$HERDR_PLUGIN_ROOT/scripts/lib.sh"

fail() { printf '\nherdr-ctx: %s\n\nPress any key to close.' "$1"; read -rsn1; exit 1; }

for bin in fzf jq; do command -v "$bin" >/dev/null || fail "'$bin' not found on PATH"; done
[ -n "$target" ] || fail "no target pane"

ws="$(ctx_pane_ws "$target")"
state_file="$(ctx_ws_file "$ws")"
current="$(cut -f1 "$state_file" 2>/dev/null)"

contexts="$(ctx_load)"
[ -n "$contexts" ] || fail "no contexts — add some to $(ctx_config_file) (see README)"

# shellcheck source=picker-ui.sh
. "$HERDR_PLUGIN_ROOT/scripts/picker-ui.sh"

# Rows: "<name>\t<mark> <padded name>\t<dim details>" — searches the name,
# returns field 1. "●" marks the context already applied to this workspace.
selected="$(
  {
    printf '%s\n' "$contexts" | awk -F'\t' -v cur="$current" '
      { n[NR] = $1; p[NR] = $2; c[NR] = $3; r[NR] = $4; s[NR] = $5
        kd[NR] = $8; sv[NR] = $9; u[NR] = $10
        if (length($1) > w) w = length($1) }
      END { if (w < 6) w = 6
            for (i = 1; i <= NR; i++) {
              mark = (n[i] == cur) ? "●" : " "
              if (kd[i] == "ocp") {
                host = sv[i]; sub(/^[a-z]+:\/\//, "", host)
                printf "%s\t%s %-*s   \t\033[2mocp · %s · %s · %s\033[0m\n", n[i], mark, w, n[i], host, u[i], s[i]
                continue
              }
              kube = (c[i] == "none") ? "no cluster" : c[i] " · " s[i]
              printf "%s\t%s %-*s   \t\033[2m%s · %s · %s\033[0m\n", n[i], mark, w, n[i], p[i], r[i], kube
            }
            printf "-\t  %-*s   \t\033[2mclear AWS/OCP/kube context from this workspace\033[0m\n", w, "(none)"
      }'
  } | picker_fzf contexts "workspace $ws · current: ${current:-none}"
)"
[ -n "$selected" ] || exit 0

if [ "$selected" = "-" ]; then
  rm -f "$state_file"
  "$herdr" workspace report-metadata "$ws" --source herdr-ctx --clear-token ctx >/dev/null 2>&1
  exit 0
fi

IFS=$'\t' read -r name profile cluster region ns creds k9s_ns kind server user insecure \
  < <(printf '%s\n' "$contexts" | awk -F'\t' -v n="$selected" '$1 == n' | head -n1)

kubeconfig=""
if [ "$kind" = ocp ]; then
  command -v oc >/dev/null || fail "'oc' not found on PATH"
  printf '\033[1m→ %s\033[0m  (OpenShift %s, user %s)\n\n' "$name" "$server" "$user"

  # 1+2. Per-context kubeconfig; `oc login` (asks for the password here in the
  #      popup) only when there's no valid token for this server and user yet.
  kubeconfig="$HOME/.kube/herdr-ctx/$name"
  mkdir -p "${kubeconfig%/*}"
  cur_server="$(oc --kubeconfig "$kubeconfig" whoami --show-server 2>/dev/null)"
  cur_user="$(oc --kubeconfig "$kubeconfig" whoami 2>/dev/null)"
  if [ "${cur_server%/}" != "${server%/}" ] || { [ "$user" != - ] && [ "$cur_user" != "$user" ]; }; then
    echo "Logging in to $server…"
    login=(oc login "$server" --kubeconfig "$kubeconfig")
    [ "$user" != - ] && login+=("--username=$user")
    [ "$insecure" = yes ] && login+=(--insecure-skip-tls-verify=true)
    "${login[@]}" || fail "oc login failed for $server"
  else
    echo "Already logged in to $server as $cur_user."
  fi
  # oc names the context "<project>/<server>/<user>"; rename it to <name> so
  # kubectl/k9s show the same name as the picker (and k9s settings stick).
  occtx="$(oc --kubeconfig "$kubeconfig" config current-context 2>/dev/null)"
  if [ -n "$occtx" ] && [ "$occtx" != "$name" ]; then
    oc --kubeconfig "$kubeconfig" config delete-context "$name" >/dev/null 2>&1
    oc --kubeconfig "$kubeconfig" config rename-context "$occtx" "$name" >/dev/null \
      || fail "could not rename kubeconfig context $occtx"
  fi
else
  command -v aws >/dev/null || fail "'aws' not found on PATH"
  printf '\033[1m→ %s\033[0m  (profile %s, region %s)\n\n' "$name" "$profile" "$region"

  # 1. SSO login if the profile has no valid session.
  if ! aws sts get-caller-identity --profile "$profile" >/dev/null 2>&1; then
    echo "Logging in via SSO…"
    aws sso login --profile "$profile" || fail "SSO login failed for profile $profile"
  fi

  # 2. Per-context kubeconfig so panes don't fight over ~/.kube/config.
  if [ "$cluster" != "none" ]; then
    kubeconfig="$HOME/.kube/herdr-ctx/$name"
    mkdir -p "${kubeconfig%/*}"
    echo "Updating kubeconfig for $cluster…"
    aws eks update-kubeconfig --name "$cluster" --profile "$profile" --region "$region" \
        --kubeconfig "$kubeconfig" --alias "$name" >/dev/null \
      || fail "aws eks update-kubeconfig failed for $cluster"
  fi
fi

if [ -n "$kubeconfig" ]; then
  # A namespace in the kubeconfig context overrides the one k9s remembers, so
  # only write one when it's not "default". kubectl falls back to "default"
  # by itself, and k9s then keeps whatever namespace you last used in it.
  if command -v kubectl >/dev/null; then
    [ "$ns" = default ] && kns="" || kns="$ns"
    kubectl --kubeconfig "$kubeconfig" config set-context --current --namespace="$kns" >/dev/null \
      || fail "could not set namespace $ns"
  fi
fi

# 2b. Seed k9s's per-context config so k9s opens this context in $k9s_ns
#     (default "all"). Only when k9s has no config for it yet, so a namespace
#     you later pick inside k9s keeps winning.
if [ -n "$kubeconfig" ] && [ "${k9s_ns:-none}" != none ] && command -v k9s >/dev/null; then
  ctx_seed_k9s "$kubeconfig" "$name" "$k9s_ns" \
    || printf 'Note: could not seed k9s namespace for %s (continuing)\n' "$name"
fi

# 3. Record it for the workspace. Every shell in the workspace (existing and
#    new) applies it before its next command, via shell.zsh.
expiration=""
[ "$kind" = aws ] && [ "$creds" = yes ] && expiration="$(aws configure export-credentials --profile "$profile" --format process 2>/dev/null | jq -r '.Expiration // empty')"
mkdir -p "${state_file%/*}"
# Empty fields are stored as "-": bash's read merges consecutive tabs.
printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$profile" "$region" "${kubeconfig:--}" "$creds" "${expiration:--}" "$kind" >"$state_file"

# Show it on the workspace's sidebar row as the $ctx token (coloured per
# environment by the [ui.sidebar.spaces] rules in config.toml).
"$herdr" workspace report-metadata "$ws" --source herdr-ctx --token "ctx=$name" >/dev/null 2>&1
