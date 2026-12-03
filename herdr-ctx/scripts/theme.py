#!/usr/bin/env python3
"""Print shell assignments for the herdr theme palette used by the picker.

Reads the theme name and [theme.custom] accent from herdr's config.toml
(HERDR_CONFIG_PATH or ~/.config/herdr/config.toml). Only tokyo-night has a
palette captured from herdr's own Go-to navigator; other themes fall back to
the terminal's ANSI colors, with any configured accent still applied.
"""
import os, pathlib, shlex, tomllib

PALETTES = {
    # Captured from herdr 0.9.5's Go-to popup.
    "tokyo-night": {
        "BG": "#1a1b26",      # popup background
        "ACCENT": "#7aa2f7",  # border, selected row
        "TEXT": "#c0caf5",    # bold row text
        "FG": "#a9b1d6",      # normal row text
        "DIM": "#565f89",     # hints, descriptions, placeholder
        "SEP": "#414868",     # separator line
    },
}
FALLBACK = {"BG": "-1", "ACCENT": "blue", "TEXT": "-1", "FG": "-1", "DIM": "8", "SEP": "8"}

path = pathlib.Path(os.environ.get("HERDR_CONFIG_PATH") or
                    pathlib.Path.home() / ".config/herdr/config.toml")
try:
    cfg = tomllib.loads(path.read_text())
except Exception:
    cfg = {}
theme = cfg.get("theme", {})
pal = dict(PALETTES.get(theme.get("name", "catppuccin"), FALLBACK))
accent = theme.get("custom", {}).get("accent") or cfg.get("ui", {}).get("accent")
if isinstance(accent, str) and accent.startswith("#"):
    pal["ACCENT"] = accent
for k, v in pal.items():
    print(f"THEME_{k}={shlex.quote(v)}")
