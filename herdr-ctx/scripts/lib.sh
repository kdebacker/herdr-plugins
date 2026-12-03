# lib.sh — shared helpers for herdr-ctx (sourced, not executed).

# HERDR_CTX_STATE_DIR / HERDR_CTX_CONFIG_DIR override the plugin's directories
# (used to test against scratch directories).
ctx_state_dir() {
  local d="${HERDR_PLUGIN_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/herdr/plugins/herdr-ctx}"
  printf '%s' "${HERDR_CTX_STATE_DIR:-$d}"
}
ctx_config_file() {
  local d="${HERDR_PLUGIN_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/herdr/plugins/config/herdr-ctx}"
  printf '%s/contexts' "${HERDR_CTX_CONFIG_DIR:-$d}"
}
# Per-workspace state file: one line,
#   "name<TAB>profile<TAB>region<TAB>kubeconfig<TAB>credentials<TAB>expiration<TAB>kind"
# for the context of that workspace (read by shell.zsh and status.sh). Empty
# fields are "-". kind is "aws" or "ocp" (files without it are "aws").
ctx_ws_file() { printf '%s/workspaces/%s' "$(ctx_state_dir)" "${1//:/_}"; }

# Workspace id of a pane ("wC:p3" -> "wC").
ctx_pane_ws() { printf '%s' "${1%%:*}"; }

# Print contexts as TSV (empty fields are "-"):
#   name profile cluster region namespace credentials k9s_namespace kind server username insecure
# kind is "aws" (EKS) or "ocp" (OpenShift; any line with server=).
# Config lines:
#   <name> [profile=..] [cluster=..|none] [region=..] [namespace=..] [credentials=yes|no] [k9s_namespace=..|none]
#   <name> server=<api url> [username=..] [insecure=yes|no] [namespace=..] [k9s_namespace=..|none]
#   defaults [region=..] [namespace=..] [credentials=..] [k9s_namespace=..] [username=..]
# Without a config file, every profile from `aws configure list-profiles` is offered.
ctx_load() {
  local file d_region="eu-west-1" d_ns="default" d_creds="yes" d_k9s="all" d_user="${USER:-}"
  file="$(ctx_config_file)"
  if [ ! -s "$file" ]; then
    command -v aws >/dev/null || return 0
    aws configure list-profiles 2>/dev/null | while read -r p; do
      [ -n "$p" ] && printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\taws\t-\t-\t-\n' "$p" "$p" "EKS-$p-private" "$d_region" "$d_ns" "$d_creds" "$d_k9s"
    done
    return 0
  fi
  local line name kv k v profile cluster region ns creds k9s server user insecure
  while IFS= read -r line || [ -n "$line" ]; do
    line="${line%%#*}"
    read -r -a f <<<"$line" || true
    [ "${#f[@]}" -gt 0 ] || continue
    name="${f[0]}"; profile="" cluster="" region="" ns="" creds="" k9s="" server="" user="" insecure=""
    for kv in "${f[@]:1}"; do
      k="${kv%%=*}"; v="${kv#*=}"
      case "$k" in
        profile) profile="$v" ;; cluster) cluster="$v" ;; region) region="$v" ;;
        namespace) ns="$v" ;; credentials) creds="$v" ;; k9s_namespace) k9s="$v" ;;
        server) server="$v" ;; username) user="$v" ;; insecure) insecure="$v" ;;
        *) printf 'herdr-ctx: ignoring unknown key "%s" on "%s"\n' "$k" "$name" >&2 ;;
      esac
    done
    if [ "$name" = defaults ]; then
      d_region="${region:-$d_region}"; d_ns="${ns:-$d_ns}"; d_creds="${creds:-$d_creds}"
      d_k9s="${k9s:-$d_k9s}"; d_user="${user:-$d_user}"
      continue
    fi
    if [ -n "$server" ]; then
      # oc stores servers as https://host:port; match that so the login check works.
      case "$server" in *://*) ;; *) server="https://$server" ;; esac
      user="${user:-$d_user}"
      printf '%s\t-\t-\t-\t%s\tno\t%s\tocp\t%s\t%s\t%s\n' "$name" "${ns:-$d_ns}" "${k9s:-$d_k9s}" \
        "$server" "${user:--}" "${insecure:-no}"
      continue
    fi
    profile="${profile:-$name}"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\taws\t-\t-\t-\n' "$name" "$profile" "${cluster:-EKS-$profile-private}" \
      "${region:-$d_region}" "${ns:-$d_ns}" "${creds:-$d_creds}" "${k9s:-$d_k9s}"
  done <"$file"
}

# Single-quote a value for safe inclusion in a shell command line.
ctx_q() { printf "'%s'" "${1//\'/\'\\\'\'}"; }

# ctx_seed_k9s <kubeconfig> <context> <namespace>
# Create k9s's per-context config with namespace.active=<namespace> if k9s has
# none yet. k9s keeps these under "$(k9s info) Context Configs"/<cluster>/<context>/
# config.yaml, where ":" and "/" in names become "-". Existing files are left alone.
ctx_seed_k9s() {
  local kubeconfig="$1" context="$2" ns="$3" root cluster dir file
  root="$(k9s info 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | sed -n 's/^Context Configs: *//p')"
  [ -n "$root" ] || return 1
  cluster="$(kubectl --kubeconfig "$kubeconfig" config view \
    -o jsonpath="{.contexts[?(@.name==\"$context\")].context.cluster}" 2>/dev/null)"
  [ -n "$cluster" ] || return 1
  dir="$root/$(printf '%s' "$cluster" | sed -E 's#[:/]+#-#g')/$(printf '%s' "$context" | sed -E 's#[:/]+#-#g')"
  file="$dir/config.yaml"
  [ -s "$file" ] && return 0
  mkdir -p "$dir" || return 1
  cat >"$file" <<YAML
k9s:
  cluster: $cluster
  namespace:
    active: $ns
    lockFavorites: false
    favorites:
      - $ns
      - default
YAML
}
