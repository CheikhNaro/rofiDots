#!/usr/bin/env bash
# caffeine : empêche la mise en veille en coupant swayidle
# Usage : caffeine [toggle|on|off|status]
STATE="${XDG_RUNTIME_DIR:-/tmp}/caffeine.swayidle"
OSD_CLIENT="$HOME/.config/mango/scripts/swayosd-focused.sh"

notify() {
    "$OSD_CLIENT" --custom-message "$1" --custom-icon preferences-system-power-management
    command -v notify-send >/dev/null && notify-send "Caffeine" "$1"
}

# Actif = état sauvegardé ET swayidle pas relancé entre-temps
is_on() { [[ -f "$STATE" ]] && ! pgrep -x -u "$UID" swayidle >/dev/null; }

on() {
    is_on && return
    pid=$(pgrep -x -u "$UID" swayidle | head -n1)
    [[ -n "$pid" ]] || { notify "swayidle ne tourne pas"; return 1; }
    cp "/proc/$pid/cmdline" "$STATE"    # garde la commande exacte
    pkill -x -u "$UID" swayidle
    notify "Activé : pas de mise en veille"
}

off() {
    is_on || { rm -f "$STATE"; return; }
    mapfile -d '' -t cmd < "$STATE"
    setsid -f "${cmd[@]}" >/dev/null 2>&1
    rm -f "$STATE"
    notify "Désactivé : veille rétablie"
}

case "${1:-toggle}" in
    on)     on ;;
    off)    off ;;
    toggle) if is_on; then off; else on; fi ;;
    status) if is_on; then echo on; else echo off; fi ;;
    *)      echo "Usage : ${0##*/} [toggle|on|off|status]" >&2; exit 2 ;;
esac