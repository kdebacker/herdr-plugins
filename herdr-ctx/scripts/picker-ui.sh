# picker-ui.sh — shared fzf UI styled like herdr's Go to navigator (sourced).
#
#   picker_fzf <noun> <footer> < rows
#
# rows:   "<value>\t<display>" lines. <display> may contain ANSI codes and
#         further tabs; fzf shows it, searches its first tab-field, and
#         picker_fzf prints the chosen <value> (empty if cancelled).
# noun:   plural shown in the placeholder and count, e.g. "tasks".
# footer: dim context line above the key hints (e.g. the directory).
#
# Two modes, like Go to:
#   browse (initial): j/k or arrows move, / starts searching, enter picks, esc closes.
#                     The query is kept empty: stray keystrokes are discarded.
#   search:           typing filters, enter picks, esc clears and returns to browse.
# The prompt doubles as the mode flag: browse shows a dim placeholder after "/".

eval "$(python3 "$HERDR_PLUGIN_ROOT/scripts/theme.py" 2>/dev/null)"
: "${THEME_BG:=-1}" "${THEME_ACCENT:=blue}" "${THEME_TEXT:=-1}" \
  "${THEME_FG:=-1}" "${THEME_DIM:=8}" "${THEME_SEP:=8}"

picker_fzf() {
  local noun="$1" footer="$2"
  local browse_prompt=" / search $noun" search_prompt=' / '
  local to_search="unbind(j,k,/,change)+change-prompt($search_prompt)+refresh-preview"
  local to_browse="clear-query+first+change-prompt($browse_prompt)+rebind(j,k,/,change)+refresh-preview"

  PICKER_FOOTER="$footer" PICKER_BROWSE_PROMPT="$browse_prompt" PICKER_NOUN="$noun" \
  PICKER_BROWSE_HINTS='↑↓/j/k rows · / search · enter select · esc close' \
  PICKER_SEARCH_HINTS='↑↓ rows · type to filter · enter select · esc back' \
  fzf \
    --ansi --layout=reverse --no-scrollbar --no-mouse \
    --with-shell='bash -c' \
    --delimiter=$'\t' --with-nth=2.. --nth=1 \
    --prompt="$browse_prompt" --pointer='' --marker='' \
    --info=inline-right --info-command='echo "$FZF_MATCH_COUNT $PICKER_NOUN"' \
    --separator='─' --highlight-line --padding=0,1,0,0 \
    --bind="j:down,k:up,/:$to_search,change:clear-query" \
    --bind='esc:transform:if [[ $FZF_PROMPT == "$PICKER_BROWSE_PROMPT" ]]; then echo abort; else echo "'"$to_browse"'"; fi' \
    --preview='printf " %s\n " "$PICKER_FOOTER"
      if [[ $FZF_PROMPT == "$PICKER_BROWSE_PROMPT" ]]; then printf %s "$PICKER_BROWSE_HINTS"
      else printf %s "$PICKER_SEARCH_HINTS"; fi' \
    --preview-window='down,2,border-none,nowrap' \
    --color="bg:$THEME_BG,preview-bg:$THEME_BG,fg:$THEME_FG,preview-fg:$THEME_DIM" \
    --color="bg+:$THEME_ACCENT,fg+:$THEME_BG:bold,hl:$THEME_ACCENT:bold,hl+:$THEME_BG:bold:underline" \
    --color="prompt:$THEME_DIM,query:$THEME_TEXT,info:$THEME_DIM,separator:$THEME_SEP" \
    --color="pointer:$THEME_BG,gutter:$THEME_BG" \
  | cut -f1
}
