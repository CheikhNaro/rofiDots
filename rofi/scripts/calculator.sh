#!/usr/bin/env bash
# rofi-calc.sh — launches the rofi calculator (rofi-calc) with the dedicated theme.
#   Ctrl+Enter .... copies the current result
#   Enter / click .. copies the result of the chosen (history) entry

out=$(rofi -show calc -modi calc -no-show-match -no-sort \
        -theme "$HOME/.config/rofi/modules/applets/calculator.rasi" \
        -terse -hint-result "" \
        -calc-command "printf %s '{result}' | wl-copy" 2>/dev/null)

# Entry selected with the mouse or with Return (rofi writes it to stdout).
[ -n "$out" ] && printf '%s' "${out##* = }" | wl-copy
