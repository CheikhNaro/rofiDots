#!/usr/bin/env bash
# rofi-calc.sh — lance la calculatrice rofi (rofi-calc) avec le thème dédié.
#   Ctrl+Entrée .... copie le résultat courant
#   Entrée / clic .. copie le résultat de l'entrée (historique) choisie

out=$(rofi -show calc -modi calc -no-show-match -no-sort \
        -theme "$HOME/.config/rofi/modules/applets/calculator.rasi" \
        -terse -hint-result "" \
        -calc-command "printf %s '{result}' | wl-copy" 2>/dev/null)

# Entrée sélectionnée à la souris ou avec Return (rofi l'écrit sur stdout).
[ -n "$out" ] && printf '%s' "${out##* = }" | wl-copy
