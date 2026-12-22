#!/usr/bin/env bash
# ─────────────────────────── rofi — toggle transparency + blur ───────────────────────────
# State read by rofi-launcher.sh on next launch.
#   ON  → semi-transparent background (colors.rasi) + visible Mango blur
#   OFF → opaque background (alpha ff) → blur hidden

STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
STATE_FILE="$STATE_DIR/rofi-style"
mkdir -p "$STATE_DIR"

state=$(cat "$STATE_FILE" 2>/dev/null || echo on)
if [ "$state" = "on" ]; then state=off; else state=on; fi
echo "$state" > "$STATE_FILE"

if command -v notify-send >/dev/null 2>&1; then
    if [ "$state" = "on" ]; then
        notify-send -a Rofi -t 1500 "Rofi" "Transparency + blur: ON"
    else
        notify-send -a Rofi -t 1500 "Rofi" "Transparency + blur: OFF"
    fi
fi
