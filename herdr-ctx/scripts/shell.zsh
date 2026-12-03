# shell.zsh — herdr-ctx: load the workspace's context into this shell.
#
# Source the copy that install-shims.sh keeps at a fixed path, from ~/.zshrc:
#   f=~/.local/state/herdr/plugins/herdr-ctx/bin/shell.zsh; [[ -r $f ]] && source $f; unset f
#
# Before each command (and before each prompt) this checks the context file of
# the herdr workspace the shell runs in, and applies it when it changed: sets
# AWS_PROFILE, AWS_REGION, AWS_DEFAULT_REGION, KUBECONFIG and, with
# credentials=yes, the exported SSO credentials (OpenShift contexts: only
# KUBECONFIG). Nothing is typed into the
# shell. Outside herdr, or in a workspace without a context, it does nothing
# (and leaves variables you set yourself alone).

[[ -n "$HERDR_PANE_ID" ]] || return 0

# State file for this shell's workspace (pane ids look like "wC:p3").
_herdr_ctx_file="${HERDR_CTX_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/herdr/plugins/herdr-ctx}/workspaces/${HERDR_PANE_ID%%:*}"
_herdr_ctx_applied=""   # contents of the state file last applied here

_herdr_ctx_sync() {
  local line=""
  [[ -r "$_herdr_ctx_file" ]] && line="$(<"$_herdr_ctx_file")"
  [[ "$line" == "$_herdr_ctx_applied" ]] && return 0

  # Context changed or was cleared: drop what we applied before.
  if [[ -n "$_herdr_ctx_applied" ]]; then
    unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN \
          AWS_CREDENTIAL_EXPIRATION AWS_REGION AWS_DEFAULT_REGION KUBECONFIG
  fi
  _herdr_ctx_applied="$line"
  [[ -n "$line" ]] || return 0

  # name profile region kubeconfig credentials expiration kind ("-" = empty)
  local -a f; f=("${(@ps:\t:)line}")
  local profile="${f[2]}" region="${f[3]}" kubeconfig="${f[4]}" creds="${f[5]}" kind="${f[7]:-aws}"
  [[ "$kubeconfig" == - ]] && kubeconfig=""

  # OpenShift: the token lives in the kubeconfig, so that's all a shell needs.
  if [[ "$kind" == ocp ]]; then
    [[ -n "$kubeconfig" ]] && export KUBECONFIG="$kubeconfig"
    return 0
  fi

  [[ -n "$profile" && "$profile" != - ]] || return 0

  export AWS_PROFILE="$profile" AWS_REGION="$region" AWS_DEFAULT_REGION="$region"
  [[ -n "$kubeconfig" ]] && export KUBECONFIG="$kubeconfig"
  if [[ "$creds" == yes ]] && (( $+commands[aws] )); then
    eval "$(aws configure export-credentials --profile "$profile" --format env 2>/dev/null)"
  fi
}

autoload -Uz add-zsh-hook
add-zsh-hook precmd  _herdr_ctx_sync
add-zsh-hook preexec _herdr_ctx_sync
