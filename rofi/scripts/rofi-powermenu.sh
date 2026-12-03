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
	killall rofi
	exit 0
fi

# (powermenu.jpg est régénéré en asynchrone par le hook Noctalia rofi-colors)

# CMDs
lastlogin="$(last "$USER" | head -n1 | tr -s ' ' | cut -d' ' -f5,6,7)"
uptime="$(uptime -p | sed -e 's/up //g')"
host="$(hostname)"

# Options
hibernate=''
shutdown=''
reboot=''
lock=''
suspend=''
logout=''

# Rofi CMD
rofi_cmd() {
	rofi -dmenu \
		-p " $USER@$host" \
		-mesg " Last Login: $lastlogin |  Uptime: $uptime" \
		-kb-custom-1 "l" \
		-kb-custom-2 "r" \
		-kb-custom-3 "s" \
		-kb-custom-4 "p" \
		-kb-custom-5 "h" \
		-kb-custom-6 "d" \
		-theme "$theme"
}

# Pass variables to rofi dmenu
run_rofi() {
	echo -e "$lock\n$suspend\n$logout\n$hibernate\n$reboot\n$shutdown" | rofi_cmd
}

# Actions (exécutées directement, sans confirmation)
do_lock()      { sleep 0.4; loginctl lock-session; }
do_suspend()   { sleep 0.4; loginctl lock-session; systemctl suspend; }
do_logout()    { sleep 0.4; loginctl terminate-user "$USER"; }
do_hibernate() { systemctl hibernate; }
do_reboot()    { sleep 0.4; systemctl reboot; }
do_shutdown()  { sleep 0.4; systemctl poweroff; }

chosen="$(run_rofi)"
rc=$?

# Raccourcis : L / R / S / P / H / D  (kb-custom-1..6 → code 10..15)
if [ "$rc" -ne 0 ]; then
	case "$rc" in
		10) do_lock ;;
		11) do_reboot ;;
		12) do_suspend ;;
		13) do_shutdown ;;
		14) do_hibernate ;;
		15) do_logout ;;
	esac
	exit 0
fi

# Sélection à la souris / Entrée
case "${chosen}" in
	"$lock")      do_lock ;;
	"$suspend")   do_suspend ;;
	"$logout")    do_logout ;;
	"$hibernate") do_hibernate ;;
	"$reboot")    do_reboot ;;
	"$shutdown")  do_shutdown ;;
esac
