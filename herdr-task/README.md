# herdr-task

A herdr plugin that fuzzy-searches the Taskfile tasks (`task --list-all`) in the
current pane's directory with fzf and runs the one you pick.

- Opens as a popup styled like herdr's Go to navigator (`prefix+g`): search line,
  separator, highlighted row, and the directory plus key hints at the bottom.
  Colors follow your herdr theme (exact for `tokyo-night`, plus any custom
  `accent`; other themes use your terminal's colors).
- Lists tasks from the current pane's working directory.
- Like Go to, it opens in browse mode: `j`/`k` or the arrow keys move, Enter
  runs, Esc closes. Press `/` to search; Esc then clears the search and
  returns to browsing.
- Lists every task, including ones without a `desc`, using `task --list-all --json`.
- The last task you ran from a Taskfile is listed first, marked `↺`, so Enter
  reruns it. This is remembered per Taskfile, so each project has its own.
- Enter runs `task <name>` in a new split below the pane you came from, in the
  same directory.

Requires `task`, `fzf` (0.58+), `jq`, and `python3` (3.11+) on PATH.

## Install

```sh
herdr plugin install kdebacker/herdr-plugins/herdr-task
```

Update with `herdr plugin update herdr-task`.

Add the following to `~/.config/herdr/config.toml`, then run `herdr server reload-config`:

```toml
[[keys.command]]
key = "prefix+t"
type = "plugin_action"
command = "herdr-task.pick"
description = "run Taskfile task"
```

For AWS/EKS contexts per workspace, see the separate `herdr-ctx` plugin. Tasks
started from this picker run in a new split, so they get the workspace's
context like any other new shell.
