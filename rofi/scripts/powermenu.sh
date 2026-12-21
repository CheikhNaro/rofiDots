#!/usr/bin/env bash

## Author : Aditya Shakya (adi1090x)
## Github : @adi1090x
#
## Rofi : Power Menu — type-5 / style-1
## Adapté : fond d'écran courant en fond, actions alignées sur wlogout/mango.

# Theme
theme="$HOME/.config/rofi/modules/applets/powermenu.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/powermenu-icons"

# Toggle : ferme rofi s'il est déjà ouvert (2e appui sur Super+L)
if pgrep -x rofi > /dev/null; then
	pkill -x rofi
	exit 0
fi

# (powermenu.jpg est actualisé par side-image.sh après un changement de fond)

build_icons() {
	local name
	mkdir -p "$cache_icons" || return 1
	for name in lock moon pause-circle logout refresh-ccw power; do
		if [ ! -r "$src_icons/$name.svg" ]; then
			printf 'powermenu: missing icon: %s\n' "$src_icons/$name.svg" >&2
			return 1
		fi
		sed 's/currentColor/#ffffff/g' "$src_icons/$name.svg" > "$cache_icons/$name.svg" || return 1
	done
}

# CMDs
lastlogin="$(last "$USER" | head -n1 | awk '{print $5, $4}')"
uptime="$(uptime -p | sed -e 's/up //g')"
host="$(hostname)"

# Rofi CMD
rofi_cmd() {
	rofi -dmenu \
		-p " $USER@$host" \
		-mesg " Last Login: $lastlogin |   Uptime: $uptime" \
		-kb-custom-1 "l" \
		-kb-custom-2 "r" \
		-kb-custom-3 "s" \
		-kb-custom-4 "p" \
		-kb-custom-5 "d" \
		-kb-custom-6 "h" \
		-theme "$theme"
}

# Pass variables to rofi dmenu
run_rofi() {
	printf '%s\0icon\x1f%s\n' \
		lock "$cache_icons/lock.svg" \
		suspend "$cache_icons/moon.svg" \
		hibernate "$cache_icons/pause-circle.svg" \
		logout "$cache_icons/logout.svg" \
		reboot "$cache_icons/refresh-ccw.svg" \
		shutdown "$cache_icons/power.svg" | rofi_cmd
}

# Actions (exécutées directement, sans confirmation — Void Linux / elogind)
# do_lock()     { sleep 0.4; loginctl lock-session; }
do_lock()     { sleep 0.4; ~/.local/bin/prism-lock; }
do_suspend()   { sleep 0.4; loginctl lock-session; loginctl suspend; }
do_hibernate() { sleep 0.4; loginctl lock-session; loginctl hibernate; }
do_logout()   { sleep 0.4; loginctl terminate-user "$USER"; }
do_reboot()   { sleep 0.4; loginctl reboot; }
do_shutdown() { sleep 0.4; loginctl poweroff; }

build_icons || exit 1
chosen="$(run_rofi)"
rc=$?

# Raccourcis : L / R / S / P / D  (kb-custom-1..5 → code 10..14)
if [ "$rc" -ne 0 ]; then
	case "$rc" in
		10) do_lock ;;
		11) do_reboot ;;
		12) do_suspend ;;
		13) do_shutdown ;;
		14) do_logout ;;
		15) do_hibernate ;;
	esac
	exit 0
fi

# Sélection à la souris / Entrée
[ -n "$chosen" ] || exit 0
case "${chosen}" in
	lock)     do_lock ;;
	suspend)  do_suspend ;;
	hibernate) do_hibernate ;;
	logout)   do_logout ;;
	reboot)   do_reboot ;;
	shutdown) do_shutdown ;;
esac
