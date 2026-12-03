# herdr plugins

Two plugins for [herdr](https://herdr.dev) (0.9.0 or newer), in separate folders that you
install on their own:

| Plugin | What it does | Needs |
|---|---|---|
| [herdr-task](herdr-task/) | Fuzzy-pick a [Taskfile](https://taskfile.dev) task in the current directory and run it in a split below. | `task`, `fzf` 0.58+, `jq`, `python3` 3.11+ |
| [herdr-ctx](herdr-ctx/) | Pick an AWS/EKS or OpenShift context per workspace. It logs in and writes a kubeconfig, and the shells load it. The tab bar and sidebar show the current context. | zsh, `fzf` 0.58+, `jq`, `python3` 3.11+, `aws` v2 (EKS), `oc` (OpenShift), optionally `kubectl`, `k9s` |

Both run on Linux and macOS.

## Install

```sh
herdr plugin install kdebacker/herdr-plugins/herdr-task
herdr plugin install kdebacker/herdr-plugins/herdr-ctx
```

herdr shows the manifest and the commands it will run before installing.
Each plugin also needs a few lines in `~/.config/herdr/config.toml`, and
herdr-ctx also needs a line in `~/.zshrc`. See each plugin's README.

Update both with `herdr plugin update`. To stay on a release, install with
`--ref v1.0.0`. Tags cover the whole repo, so one tag pins both plugins.

## Developing

To try out local changes, link a checkout instead of installing it:

```sh
herdr plugin uninstall herdr-ctx            # if it was installed from GitHub
herdr plugin link "$PWD/herdr-ctx"
```

To release, bump `version` in the `herdr-plugin.toml` of each plugin you changed, then tag the repo (`git tag v1.1.0`) and push the tag.
