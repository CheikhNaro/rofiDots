#!/usr/bin/env bash
# ─────────────────────────── rofi — bascule transparence + blur ───────────────────────────
# État lu par rofi-launcher.sh au prochain lancement.
#   ON  → fond semi-transparent (colors.rasi) + blur de Mango visible
#   OFF → fond opaque (alpha ff) → blur masqué

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
STATE_FILE="$STATE_DIR/rofi-style"
mkdir -p "$STATE_DIR"

state=$(cat "$STATE_FILE" 2>/dev/null || echo on)
if [ "$state" = "on" ]; then state=off; else state=on; fi
echo "$state" > "$STATE_FILE"

if command -v notify-send >/dev/null 2>&1; then
    if [ "$state" = "on" ]; then
        notify-send -a Rofi -t 1500 "Rofi" "Transparence + blur : ON"
    else
        notify-send -a Rofi -t 1500 "Rofi" "Transparence + blur : OFF"
    fi
fi
