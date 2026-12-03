# herdr-ctx

Switches the AWS/EKS or OpenShift "context" of a workspace: pick from a list with fzf, and
the plugin logs in, writes a kubeconfig, and every zsh shell in the workspace
loads the env vars before its next command. New panes, splits and tabs in the
workspace get the same context. Nothing is typed into your shells. The focused
workspace's context is shown in the tab bar.

## What happens when you pick a context

Picking a context runs these steps in a popup over the current pane:

1. If `aws sts get-caller-identity --profile <profile>` fails, it runs
   `aws sso login --profile <profile>`.
2. It runs `aws eks update-kubeconfig` into a separate file per context,
   `~/.kube/herdr-ctx/<name>`, and sets that context's namespace in it.
   Your `~/.kube/config` is never changed.
3. If k9s is installed and has no settings for this context yet, it creates
   them so k9s opens the context in the `all` namespace (set with
   `k9s_namespace=`). Existing k9s settings are never changed, so a namespace
   you pick inside k9s keeps sticking. This only works while `namespace=` is
   `default`: k9s always opens a context in the kubeconfig's namespace when
   one is set, so the plugin leaves it unset for `default`.
4. It records the context for the workspace. The tab bar shows the focused
   workspace's context as `kube-prod · eu-west-1` (with `· expired` once the
   exported credentials expire), and the sidebar can show each workspace's
   context in a colour per environment (see Install).
5. Each zsh shell in the workspace notices the change before its next command
   (through `scripts/shell.zsh`, see Install) and sets `AWS_PROFILE`,
   `AWS_REGION`, `AWS_DEFAULT_REGION`, `KUBECONFIG` and, unless
   `credentials=no`, the exported SSO credentials. A shell that is busy, for
   example running k9s, picks it up once it's back at its prompt.

Each workspace has its own context, so you can keep `kube-dev` in one workspace
and `kube-prod` in another. New panes, splits and tabs load the workspace's
context when their shell starts, and so do tasks started from herdr-task's picker.
The `(none)` entry unsets all of these variables in every shell of the
workspace. Outside a workspace with a context, the shell hook leaves your own
`AWS_*`/`KUBECONFIG` settings alone.

Requires zsh, `aws` (v2), `fzf`, `jq`, and optionally `kubectl` (for the namespace).

## OpenShift contexts

A context with `server=` is an OpenShift cluster. Picking it:

1. Uses a separate kubeconfig per context, `~/.kube/herdr-ctx/<name>`.
2. If that kubeconfig has no valid token for the server and user (checked with
   `oc whoami`), it runs `oc login <server> --username=<user>` in the popup,
   which asks for your password there. When the token expires, just pick the
   context again.
3. Renames oc's `<project>/<server>/<user>` kubeconfig context to `<name>`,
   sets the namespace, and seeds k9s the same way as for EKS.
4. Shells in the workspace get only `KUBECONFIG`; `AWS_*` variables are
   unset. The tab bar shows `ocp-dev · ocp`.

Requires `oc` on PATH.

## Contexts

Put your list in `$(herdr plugin config-dir herdr-ctx)/contexts`
(`~/.config/herdr/plugins/config/herdr-ctx/contexts`). One context per line,
`<name> [key=value ...]`:

| Key | Meaning | Default |
|---|---|---|
| `profile=` | AWS profile | `<name>` |
| `cluster=` | EKS cluster, or `none` | `EKS-<profile>-private` |
| `region=` | AWS region | from `defaults`, else `eu-west-1` |
| `namespace=` | kubectl namespace. Anything other than `default` also overrides k9s's namespace | from `defaults`, else `default` |
| `credentials=` | `yes`/`no`: also export `AWS_ACCESS_KEY_ID`/… into the shell | `yes` |
| `k9s_namespace=` | namespace k9s starts in the first time it opens the context, or `none` | from `defaults`, else `all` |
| `server=` | OpenShift API URL; makes this an OpenShift context (ignores `profile`/`cluster`/`region`/`credentials`) | — |
| `username=` | OpenShift user for `oc login` | from `defaults`, else `$USER` |
| `insecure=` | `yes`: pass `--insecure-skip-tls-verify` to `oc login` | `no` |

A `defaults` line sets the defaults for the lines below it; `#` starts a comment.

```
defaults region=eu-west-1 namespace=default
kube-dev                                   # profile kube-dev, cluster EKS-kube-dev-private
kube-prd    namespace=monitoring
data-dev    profile=data-dev cluster=EKS-data-dev-private region=eu-central-1
billing-dev cluster=none                   # AWS only, no kubeconfig
ocp-dev     server=https://api.cluster1.example.com:6443 username=jdoe
```

Without this file, the picker lists every profile from
`aws configure list-profiles`, with the cluster `EKS-<profile>-private`.

## Install

```sh
herdr plugin install kdebacker/herdr-plugins/herdr-ctx
herdr plugin action invoke herdr-ctx.setup                 # see "Fixed script paths"
mkdir -p "$(herdr plugin config-dir herdr-ctx)"
$EDITOR "$(herdr plugin config-dir herdr-ctx)/contexts"     # start from contexts.example
```

Add this to the end of `~/.zshrc` (then open new shells, or run
`source ~/.zshrc` in existing ones):

```sh
# herdr-ctx: load the herdr workspace's context
f=~/.local/state/herdr/plugins/herdr-ctx/bin/shell.zsh; [[ -r $f ]] && source $f; unset f
```

Add the following to `~/.config/herdr/config.toml`, then run `herdr server reload-config`:

```toml
[[keys.command]]
key = "prefix+shift+c"
type = "plugin_action"
command = "herdr-ctx.pick"
description = "switch context"

[ui]
# Shows the focused workspace's context in the tab bar.
tab_bar_right = [
  { type = "command", command = "bash ~/.local/state/herdr/plugins/herdr-ctx/bin/status.sh", interval_seconds = 2, timeout_seconds = 2 },
]
```

Update with `herdr plugin update herdr-ctx`. Pin a release with
`herdr plugin install kdebacker/herdr-plugins/herdr-ctx --ref v1.0.0`.

### Fixed script paths

`~/.zshrc` and `config.toml` need paths that don't change, but `herdr plugin
install` puts every installed version in a new directory. So the plugin copies
`shell.zsh`, `status.sh` and `lib.sh` to
`~/.local/state/herdr/plugins/herdr-ctx/bin/` (or under `$XDG_STATE_HOME`). It
does this at every herdr startup, each time you open the picker, and when you
run `herdr plugin action invoke herdr-ctx.setup`. After `herdr plugin update`,
the new copies arrive the next time you open the picker or restart herdr.

When developing with `herdr plugin link`, you can point both at
`<checkout>/scripts/` directly instead.

Optional: show each workspace's context on its sidebar row, coloured per
environment. The picker reports it as the workspace metadata token `$ctx`; the
rules match on the context name (first match wins). Merge this into an
existing `[ui.sidebar.spaces]` table if you have one:

```toml
[ui.sidebar.spaces]
rows = [
  ["state_icon", "workspace"],
  ["branch", "git_status"],
  [{ token = "$ctx", fg = "#a9b1d6", rules = [
    { contains = "prod", fg = "#f7768e", bold = true },
    { contains = "beta", fg = "#ff9e64" },
    { contains = "acc", fg = "#9ece6a" },
    { contains = "dev", fg = "#7aa2f7" },
    { contains = "lab", fg = "#737aa2" },
  ] }],
]
```

Herdr can't colour tab bar entries or row backgrounds, so the colour is only
on the sidebar text.
