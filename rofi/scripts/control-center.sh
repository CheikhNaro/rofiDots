#!/usr/bin/env bash

## Rofi: Control Center (4x6) — script mode (ROFI_RETV) & single click

theme="$HOME/.config/rofi/modules/applets/control-center.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/cc-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
scripts_dir="$HOME/.config/rofi/scripts"
osd_client="$HOME/.config/mango/scripts/swayosd-focused.sh"

# Buttons : name -> SVG files in feather-icons directory
items=(
	# Rofi fills columns top to bottom: each group of 4 = one column.
	"wifi:wifi.svg"
	"caffeine:coffee.svg"
	"calculator:calculator.svg"
	"screenshot:screenshot.svg"
	"bluetooth:bluetooth.svg"
	"media:music.svg"
	"calendar:calendar.svg"
	"monitor:monitor.svg"
	"volume:volume-2.svg"
	"colorpicker:color-picker.svg"
	"airplane:airplane.svg"
	"wallhaven:image.svg"
	"dnd:bell-off.svg"
	"lens:google-lens.svg"
	"downloads:download.svg"
	"notifications:message-notification.svg"
	"brightness:sun.svg"
	"ocr:ocr-doc.svg"
	"linksy:smartphone.svg"
	"qrcode:qr-code.svg"
	"powerprofile:battery-half.svg"
	"recorder:video-off.svg"
	"sysmon:health-outline.svg"
	"pomodoro:timers.svg"
)
profile_icons=(feather.svg balanced.svg performance.svg)

build_icons() {
	local fg cached entry svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons"
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"
	for entry in "${items[@]}"; do
		svg="${entry#*:}"
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg" > "$cache_icons/$svg"
		fi
	done
	for svg in "${profile_icons[@]}"; do
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg" > "$cache_icons/$svg"
		fi
	done
	if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/video.svg" ]; then
		sed "s/currentColor/$fg/g" "$src_icons/video.svg" > "$cache_icons/video.svg"
	fi
	[ "$cached" != "$fg" ] && printf '%s' "$fg" > "$cache_icons/.color"
}

pango_escape() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

# Readable compositor name, derived from XDG_CURRENT_DESKTOP (dynamic).
compositor_name() {
	local raw="${XDG_CURRENT_DESKTOP:-}"
	raw="${raw%%:*}"
	case "$raw" in
		mango)    printf 'Mango' ;;
		hyprland) printf 'Hyprland' ;;
		sway)     printf 'Sway' ;;
		niri)     printf 'Niri' ;;
		river)    printf 'River' ;;
		labwc)    printf 'labwc' ;;
		"")       printf 'unknown' ;;
		*)        printf '%s' "$raw" ;;
	esac
}

# Compositor version: queries its binary (--version then -v).
compositor_version() {
	local raw name candidate bin out ver
	raw="${XDG_CURRENT_DESKTOP:-}"
	name="${raw%%:*}"
	[ -n "$name" ] || return 0

	bin=""
	for candidate in "$name" "${name,,}"; do
		if command -v "$candidate" >/dev/null 2>&1; then
			bin="$candidate"
			break
		fi
	done
	[ -n "$bin" ] || return 0

	# `--version` first; if the output has no number (e.g. mango prints its usage), try `-v`.
	out="$(timeout 0.5s "$bin" --version 2>/dev/null)" || true
	if ! printf '%s' "$out" | grep -qE '[0-9]+\.[0-9]+'; then
		out="$(timeout 0.5s "$bin" -v 2>/dev/null)" || true
	fi
	ver="$(printf '%s' "$out" | grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)*' | head -n 1)"
	[ -n "$ver" ] && printf '%s' "$ver"
}

compositor_label() {
	local name ver
	name="$(compositor_name)"
	ver="$(compositor_version)"
	if [ -n "$ver" ]; then
		printf '%s %s' "$name" "$ver"
	else
		printf '%s' "$name"
	fi
}

# Pretty distro name, read from /etc/os-release (PRETTY_NAME, otherwise NAME).
os_pretty_name() {
	local pretty=""
	if [ -r /etc/os-release ]; then
		pretty="$(awk -F= '/^PRETTY_NAME=/ { sub(/^[^=]*=/, ""); gsub(/^"|"$/, ""); print; exit }' /etc/os-release)"
		[ -n "$pretty" ] || pretty="$(awk -F= '/^NAME=/ { sub(/^[^=]*=/, ""); gsub(/^"|"$/, ""); print; exit }' /etc/os-release)"
	fi
	printf '%s' "${pretty:-unknown}"
}

launch_applet() {
	(sleep 0.1; env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$scripts_dir/$1") >/dev/null 2>&1 &
	exit 0
}

launch_external() {
	(sleep 0.1; env -u ROFI_RETV "$1") >/dev/null 2>&1 &
	exit 0
}

do_action() {
	case "$1" in
		wifi)         launch_applet "wifi.sh" ;;
		caffeine)     "$scripts_dir/caffeine.sh" toggle >/dev/null 2>&1 ;;
		bluetooth)    launch_applet "bluetooth.sh" ;;
		recorder)     if [ "$("$scripts_dir/screen-recorder.sh" status 2>/dev/null)" = recording ]; then
			"$scripts_dir/screen-recorder.sh" stop >/dev/null 2>&1
		else
			(sleep 0.15; env -u ROFI_RETV bash -c "qs kill -c quickScreenShot 2>/dev/null || QSS_ACTION=record qs -c quickScreenShot -n") >/dev/null 2>&1 &
			exit 0
		fi ;;
		volume)       launch_applet "volume.sh" ;;
		powerprofile) launch_applet "battery.sh" ;;
		dnd)          if pgrep -x swaync >/dev/null 2>&1; then
			if timeout 1s swaync-client --toggle-dnd >/dev/null 2>&1; then
				dnd_state="$(timeout 1s swaync-client --get-dnd 2>/dev/null)" || dnd_state=off
				case "$dnd_state" in
					true|on|1)  "$osd_client" --custom-message "DND enabled" --custom-icon notifications ;;
					*)          "$osd_client" --custom-message "DND disabled" --custom-icon notifications-disabled ;;
				esac
			else
				printf 'control-center: swaync-client could not toggle DND\n' >&2
			fi
		else
			printf 'control-center: swaync is not running\n' >&2
		fi ;;
		media)        launch_applet "music.sh" ;;
		brightness)   launch_applet "brightness.sh" ;;
		colorpicker)  launch_external "$scripts_dir/colorpicker.sh" ;;
		lens)         launch_external "$scripts_dir/google-lens.sh" ;;
		downloads)    (xdg-open "$HOME/Téléchargements") >/dev/null 2>&1 & exit 0 ;;
		ocr)          launch_applet "ocr.sh" ;;
		calculator)   launch_external "$scripts_dir/calculator.sh" ;;
		calendar)     launch_applet "calendar.sh" ;;
		airplane)     if ! LC_ALL=C rfkill -rno SOFT 2>/dev/null | grep -q '^unblocked$'; then
			rfkill unblock all >/dev/null 2>&1 || true
			nmcli radio wifi on >/dev/null 2>&1 || true
			"$osd_client" --custom-message "Airplane mode disabled" --custom-icon airplane-mode-disabled
		else
			rfkill block all >/dev/null 2>&1 || true
			nmcli radio all off >/dev/null 2>&1 || true
			"$osd_client" --custom-message "Airplane mode enabled" --custom-icon airplane-mode
		fi ;;
		linksy)       (sleep 0.1; flatpak run mg.diary.linksy.Linksy) >/dev/null 2>&1 & exit 0 ;;
		sysmon)       (sleep 0.1; env -u ROFI_RETV kitty -1 -e btop) >/dev/null 2>&1 & exit 0 ;;
		screenshot)   (sleep 0.15; env -u ROFI_RETV bash -c "qs kill -c quickScreenShot 2>/dev/null || qs -c quickScreenShot -n") >/dev/null 2>&1 & exit 0 ;;
		monitor)      launch_external "$HOME/.config/mango/scripts/mangomon_gui.py" ;;
		notifications) (sleep 0.1; env -u ROFI_RETV swaync-client -t -sw) >/dev/null 2>&1 & exit 0 ;;
		wallhaven)    (sleep 0.1; env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$scripts_dir/rofipaper.sh" wallhaven) >/dev/null 2>&1 & exit 0 ;;
		qrcode)       launch_applet "qrcode.sh" ;;
		pomodoro)     launch_applet "pomodoro.sh" ;;
		avatar)       (sleep 0.1; env -u ROFI_RETV xdg-open "$HOME/.faces") >/dev/null 2>&1 & exit 0 ;;
	esac
}

# "Now playing" line from "player\x1fstatus\x1fartist\x1ftitle".
# Same priority as music.sh: a local player comes before the browser.
now_playing() {
	local name instance status artist title score best=0 text="" icon
	while IFS=$'\x1f' read -r name instance status artist title; do
		[[ -n $title && $name != playerctld ]] || continue
		case "${name,,}" in
			firefox*|chromium*|chrome*|brave*|vivaldi*|opera*|edge*|msedge*|librewolf*|zen*|floorp*|qutebrowser*|epiphany*|plasma-browser*|kdeconnect*)
				[ "$status" = Playing ] || continue
				score=1 ;;
			*)	case "$status" in
					Playing) score=3 ;;
					Paused)  score=2 ;;
					*)       continue ;;
				esac ;;
		esac
		(( score > best )) || continue
		best=$score
		target=$instance
		icon="󰎈"; [ "$status" = Paused ] && icon="󰏤"
		text="${artist:+$artist - }$title"
	done <<<"$1"
	# "target": returns only the displayed player (for the stop button)
	if [ "${2:-}" = target ]; then printf '%s' "${target:-}"; return 0; fi
	[ -n "$text" ] || return 0
	(( ${#text} > 30 )) && text="${text:0:29}…"
	printf '%s  %s' "$icon" "$(pango_escape "$text")"
}

track_info() {
	timeout 0.5s playerctl -a metadata --format $'{{playerName}}\x1f{{playerInstance}}\x1f{{status}}\x1f{{artist}}\x1f{{title}}' 2>/dev/null
}

# Actually stops the displayed player (mpv closes completely).
stop_music() {
	local player pid
	player="$(now_playing "$(track_info)" target)"
	if [ -n "$player" ]; then
		timeout 1s playerctl -p "$player" stop >/dev/null 2>&1
	else
		# mpv launched by music.sh but invisible to playerctl
		pid="$(cat "${XDG_RUNTIME_DIR:-/tmp}/rofi-music.mpv" 2>/dev/null)"
		[ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = mpv ] && kill "$pid"
	fi
	sleep 0.3
}

print_menu() {
	local label prompt_text message_text account_name user_name host_name desktop_name os_name dnd_state power_profile profile_icon recording=0 airplane_on=0 active_idx=() active="" entry name svg bluetooth_powered status_dir pid wifi_state caffeine_state recorder_state player_state brightness_state pomodoro_state track_data track_line
	account_name="${USER:-$(id -un)}"
	user_name="$(getent passwd "$account_name" | cut -d: -f5 | cut -d, -f1)"
	user_name=" ${user_name:-$account_name}"
	user_name="$(pango_escape "$user_name")"
	host_name="$(pango_escape "$(hostname)")"
	desktop_name="$(pango_escape "$(compositor_label)")"
	os_name="$(pango_escape "$(os_pretty_name)")"
	# line_height (Pango >= 1.50): line spacing of prompt lines (factor, 1.0 = normal).
	prompt_text="<span line_height='1.3'>${user_name}&#10;<span font_desc='JetBrainsMono Nerd Font Bold 13'>${account_name}@${host_name}</span>&#10;<span font_desc='JetBrainsMono Nerd Font Bold 13'>${desktop_name}</span>&#10;<span font_desc='JetBrainsMono Nerd Font Bold 13'>${os_name}</span></span>"
	message_text="It is $(LC_TIME=C date '+%I:%M %p ~ %a %d %B')"

	if ! status_dir="$(mktemp -d)"; then
		printf 'control-center: could not create temporary status directory\n' >&2
		return 1
	fi
	local status_pids=()
	track_info >"$status_dir/track" & status_pids+=("$!")
	timeout 0.5s nmcli radio wifi >"$status_dir/wifi" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s "$scripts_dir/caffeine.sh" status >"$status_dir/caffeine" 2>/dev/null & status_pids+=("$!")
	(timeout 0.5s powerprofilesctl get >"$status_dir/power-profile" 2>/dev/null || : >"$status_dir/power-profile") & status_pids+=("$!")
	timeout 0.5s bluetoothctl show >"$status_dir/bluetooth" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s "$scripts_dir/screen-recorder.sh" status >"$status_dir/recorder" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s playerctl -a status >"$status_dir/player" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s "$scripts_dir/brightness.sh" status >"$status_dir/brightness" 2>/dev/null & status_pids+=("$!")
	timeout 0.5s "$scripts_dir/pomodoro.sh" state >"$status_dir/pomodoro" 2>/dev/null & status_pids+=("$!")
	(
		if pgrep -x swaync >/dev/null 2>&1; then
			timeout 0.5s swaync-client --get-dnd 2>/dev/null || echo off
		else
			echo off
		fi
	) >"$status_dir/dnd" &
	status_pids+=("$!")
	LC_ALL=C timeout 0.5s rfkill -rno SOFT >"$status_dir/rfkill" 2>/dev/null & status_pids+=("$!")

	for pid in "${status_pids[@]}"; do
		wait "$pid" || true
	done
	wifi_state=$(<"$status_dir/wifi")
	caffeine_state=$(<"$status_dir/caffeine")
	power_profile=$(<"$status_dir/power-profile")
	bluetooth_powered="$(awk -F': ' '$1 ~ /^[[:space:]]*Powered[[:space:]]*$/ {print $2; exit}' "$status_dir/bluetooth")"
	recorder_state=$(<"$status_dir/recorder")
	player_state=$(<"$status_dir/player")
	brightness_state=$(<"$status_dir/brightness")
	pomodoro_state=$(<"$status_dir/pomodoro")
	dnd_state=$(<"$status_dir/dnd")
	rfkill_state=$(<"$status_dir/rfkill")
	track_data=$(<"$status_dir/track")
	rm -rf -- "$status_dir"

	if [ "$wifi_state" = "enabled" ]; then
		active_idx+=(0)
	fi

	if [ "$caffeine_state" = "on" ]; then
		active_idx+=(1)
	fi

	profile_icon="battery-half.svg"
	case "$power_profile" in
		power-saver) profile_icon=feather.svg; active_idx+=(20) ;;
		balanced)    profile_icon=balanced.svg; active_idx+=(20) ;;
		performance) profile_icon=performance.svg; active_idx+=(20) ;;
		"")          printf 'control-center: could not read active power profile\n' >&2 ;;
		*)           printf 'control-center: unknown power profile: %s\n' "$power_profile" >&2 ;;
	esac

	if [ "$bluetooth_powered" = "yes" ]; then
		active_idx+=(4)
	fi

	if [ "$recorder_state" = "recording" ]; then
		recording=1
		active_idx+=(21)
	fi

	# Media tile lit while a media is running (playing or paused)
	track_line="$(now_playing "$track_data")"
	if [ -n "$track_line" ]; then
		active_idx+=(5)
	fi

	if [ "$brightness_state" = "on" ]; then
		active_idx+=(16)
	fi

	if [ "$pomodoro_state" = "on" ]; then
		active_idx+=(23)
	fi

	case "$dnd_state" in
		true|on|1)   dnd_state=on; active_idx+=(12) ;;
		false|off|0) dnd_state=off ;;
		*)           dnd_state=off ;;
	esac

	if ! grep -q '^unblocked$' <<<"$rfkill_state"; then
		airplane_on=1
		active_idx+=(10)
	fi

	if [ "${#active_idx[@]}" -gt 0 ]; then
		active="$(IFS=,; echo "${active_idx[*]}")"
	fi

	[ -n "$track_line" ] && message_text+="&#10;<span font_desc='JetBrainsMono Nerd Font Bold 14'>${track_line}</span>"

	# Stop button: visible only when media is running.
	# (the "theme" header only changes colors; both states are specified
	# because what the script sends stays applied until the next change)
	if [ -n "$track_line" ]; then
		printf '\0theme\x1f%s\n' 'button-stop { background-color: @bg; text-color: white; }'
	else
		printf '\0theme\x1f%s\n' 'button-stop { background-color: transparent; text-color: transparent; }'
	fi
	printf '\0prompt\x1f%s\n' "$prompt_text"
	printf '\0message\x1f%s\n' "$message_text"
	printf '\0active\x1f%s\n' "$active"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '\0use-hot-keys\x1ftrue\n'

	for entry in "${items[@]}"; do
		name="${entry%%:*}"
		svg="${entry#*:}"
		[[ $name == powerprofile ]] && svg=$profile_icon
		[[ $name == recorder && $recording == 1 ]] && svg=video.svg
		# Label shown in the tile; $1 remains the internal name.
		case "$name" in
			dnd)          label="Do Not Disturb" ;;
			ocr)          label="OCR" ;;
			qrcode)       label="QR Code" ;;
			colorpicker)  label="Color Picker" ;;
			powerprofile) label="Power Profile" ;;
			sysmon)       label="System Monitor" ;;
			airplane)     label="Airplane Mode" ;;	
			lens)         label="Google lens" ;;		
			recorder)     label="Screen Recorder" ;;
			linksy)       label="Phone Connect" ;;
			*)            label="${name^}" ;;
		esac
		printf '%s\0icon\x1f%s/%s\x1fdisplay\x1f%s\n' "$name" "$cache_icons" "$svg" "$label"
	done
}

# Called by rofi
if [ -n "$ROFI_RETV" ]; then
	case "$ROFI_RETV" in
		1)  do_action "$1" ;;
		10) do_action avatar ;; 
		11) stop_music ;;
	esac
	print_menu
	exit 0
fi

# Toggle : close rofi if already open
if pgrep -x rofi > /dev/null; then
	pkill -x rofi
	exit 0
fi

build_icons
exec rofi -show control-center -modes "control-center:$(readlink -f "$0")" \
	-show-icons -theme "$theme" \
	-kb-custom-1 "Alt+a" \
	-kb-custom-2 "Alt+s" \
	-me-select-entry '' -me-accept-entry MousePrimary