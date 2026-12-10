#!/usr/bin/env bash

## Author : Aditya Shakya (adi1090x)
## Github : @adi1090x
#
## Rofi : Power Menu — type-5 / style-1
## Adapté : wallpaper Noctalia en fond, actions alignées sur wlogout/mango.

# Theme
theme="$HOME/.config/rofi/modules/powermenu.rasi"

# Toggle : ferme rofi s'il est déjà ouvert (2e appui sur Super+L)
if pgrep -x rofi > /dev/null; then
	pkill -x rofi
	exit 0
fi

# (powermenu.jpg est régénéré en asynchrone par le hook Noctalia rofi-colors)

# CMDs
lastlogin="$(last "$USER" | head -n1 | tr -s ' ' | cut -d' ' -f5,6,7)"
uptime="$(uptime -p | sed -e 's/up //g')"
host="$(hostname)"

# Options
shutdown=''
reboot=''
lock=''
suspend=''
logout=''

# Indice de raccourci : sous l'icône, avec espace, calé vers le coin bas-droit
hint() {
	local pad
	pad=$(printf '\u00a0%.0s' {1..10})
	printf '\n<span font_desc="JetBrainsMono Nerd Font 4">\u00a0</span>\n<span font_desc="JetBrainsMono Nerd Font 11" weight="bold" alpha="70%%">%s(%s)</span>' "$pad" "$1"
}

# Rofi CMD
rofi_cmd() {
	rofi -dmenu \
		-markup-rows \
		-sep $'\x1f' \
		-p " $USER@$host" \
		-mesg " Last Login: $lastlogin |  Uptime: $uptime" \
		-kb-custom-1 "l" \
		-kb-custom-2 "r" \
		-kb-custom-3 "s" \
		-kb-custom-4 "p" \
		-kb-custom-5 "d" \
		-theme "$theme"
}

# Icône à taille fixe (la hauteur de ligne du widget reste plus grande pour l'indice)
icon() {
	printf '<span font_desc="feather 32">%s</span>' "$1"
}

# Pass variables to rofi dmenu
run_rofi() {
	local sep=$'\x1f'
	printf '%s' \
		"$(icon "$lock")$(hint L)" "$sep" \
		"$(icon "$suspend")$(hint S)" "$sep" \
		"$(icon "$logout")$(hint D)" "$sep" \
		"$(icon "$reboot")$(hint R)" "$sep" \
		"$(icon "$shutdown")$(hint P)" | rofi_cmd
}

# Actions (exécutées directement, sans confirmation — Void Linux / elogind)
do_lock()     { sleep 0.4; loginctl lock-session; }
# do_lock()     { sleep 0.4; /home/akhi_yucef/.local/bin/prism-lock; }
do_suspend()  { sleep 0.4; loginctl lock-session; loginctl suspend; }
do_logout()   { sleep 0.4; loginctl terminate-user "$USER"; }
do_reboot()   { sleep 0.4; loginctl reboot; }
do_shutdown() { sleep 0.4; loginctl poweroff; }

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
	esac
	exit 0
fi

# Sélection à la souris / Entrée (les lignes contiennent du markup : match sur le glyphe)
[ -n "$chosen" ] || exit 0
case "${chosen}" in
	*"$lock"*)     do_lock ;;
	*"$suspend"*)  do_suspend ;;
	*"$logout"*)   do_logout ;;
	*"$reboot"*)   do_reboot ;;
	*"$shutdown"*) do_shutdown ;;
esac
