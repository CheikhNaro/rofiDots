#!/usr/bin/env bash

theme="$HOME/.config/rofi/modules/applets/battery.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/battery-icons"
colors_file="$HOME/.config/rofi/colors.rasi"

notify() {
	if ! notify-send -u low -a "Battery" "$1" "$2"; then
		printf 'battery: notification failed: %s\n' "$1" >&2
		return 1
	fi
}

upower_field() {
	awk -F: -v key="$1" '
		{
			name = $1
			sub(/^[[:space:]]+/, "", name)
			sub(/[[:space:]]+$/, "", name)
			if (name == key) {
				value = substr($0, index($0, ":") + 1)
				sub(/^[[:space:]]+/, "", value)
				sub(/[[:space:]]+$/, "", value)
				print value
				exit
			}
		}
	' <<<"$2"
}

battery_info() {
	local devices device output
	if ! devices="$(upower -e 2>&1)"; then
		printf '%s' "$devices"
		return 1
	fi
	device="$(awk '/\/battery/ {print; exit}' <<<"$devices")"
	if [[ -z $device ]]; then
		printf 'UPower did not report a battery device'
		return 1
	fi
	if ! output="$(upower -i "$device" 2>&1)"; then
		printf '%s' "$output"
		return 1
	fi
	printf '%s' "$output"
}

build_icons() {
	local fg cached svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons" || return 1
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"

	for svg in feather balanced performance battery-half battery-health settings; do
		if [[ ! -r $src_icons/$svg.svg ]]; then
			printf 'battery: missing icon source: %s\n' "$src_icons/$svg.svg" >&2
			return 1
		fi
		if [[ $cached != "$fg" || ! -f $cache_icons/$svg.svg ]]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg" || return 1
		fi
	done
	printf '%s' "$fg" > "$cache_icons/.color"
}

profile_name() {
	case "$1" in
		power-saver) printf 'Energy saver' ;;
		balanced)    printf 'Balanced' ;;
		performance) printf 'Performance' ;;
		*)           printf 'Unavailable' ;;
	esac
}

set_profile() {
	local profile="$1" output detail
	if ! output="$(timeout 5s powerprofilesctl set "$profile" 2>&1)"; then
		detail="${output%%$'\n'*}"
		[[ -n $detail ]] || detail="Command timed out or failed"
		printf 'battery: could not set profile %s: %s\n' "$profile" "$detail" >&2
		notify "Could not set power profile" "$detail"
		return 1
	fi
}

show_remaining() {
	local info percentage state time
	if ! info="$(battery_info 2>&1)"; then
		printf 'battery: could not read remaining battery information: %s\n' "$info" >&2
		notify "Battery information unavailable" "$info"
		return 1
	fi

	percentage="$(upower_field percentage "$info")"
	state="$(upower_field state "$info")"
	case "$state" in
		fully-charged) time="Fully charged" ;;
		charging|pending-charge)
			time="$(upower_field 'time to full' "$info")"
			[[ -n $time ]] && time="Time to full: $time" || time="Time to full unavailable"
			;;
		*)
			time="$(upower_field 'time to empty' "$info")"
			[[ -n $time ]] && time="Time remaining: $time" || time="Time remaining unavailable"
			;;
	esac
	[[ -n $percentage ]] || percentage="Unknown"
	notify "Battery remaining" "$percentage · $time"
}

show_health() {
	local info capacity full design full_value design_value ratio details
	if ! info="$(battery_info 2>&1)"; then
		printf 'battery: could not read battery health: %s\n' "$info" >&2
		notify "Battery information unavailable" "$info"
		return 1
	fi

	capacity="$(upower_field capacity "$info")"
	full="$(upower_field energy-full "$info")"
	design="$(upower_field energy-full-design "$info")"
	full_value="${full%% *}"
	design_value="${design%% *}"
	ratio="$capacity"
	if [[ ! $ratio =~ ^[0-9]+([.][0-9]+)?%$ ]] &&
		[[ $full_value =~ ^[0-9]+([.][0-9]+)?$ && $design_value =~ ^[0-9]+([.][0-9]+)?$ ]]; then
		ratio="$(awk -v full="$full_value" -v design="$design_value" 'BEGIN { if (design > 0) printf "%.0f%%", full / design * 100 }')"
	fi
	[[ -n $ratio ]] || ratio="Unknown"
	if [[ -n $full && -n $design ]]; then
		details="$full / $design · $ratio of design capacity"
	else
		details="$ratio of design capacity"
	fi
	notify "Battery health" "$details"
}

run_diagnostic() {
	if ! command -v powertop >/dev/null 2>&1; then
		printf 'battery: powertop is not installed\n' >&2
		notify "Diagnostic unavailable" "powertop is not installed"
		return 1
	fi
	if ! command -v kitty >/dev/null 2>&1; then
		printf 'battery: kitty terminal is not available\n' >&2
		notify "Diagnostic unavailable" "kitty terminal is not available"
		return 1
	fi
	kitty -- powertop >/dev/null 2>&1 </dev/null &
}

do_action() {
	case "$1" in
		power-saver) set_profile power-saver ;;
		balanced) set_profile balanced ;;
		performance) set_profile performance ;;
		battery-remaining) show_remaining ;;
		battery-health) show_health ;;
		battery-diagnostic) run_diagnostic ;;
	esac
}

row() { printf '%s\0icon\x1f%s/%s.svg\n' "$1" "$cache_icons" "$2"; }

print_menu() {
	local profile profile_label info percentage state state_label active=""
	profile="$(timeout 2s powerprofilesctl get 2>/dev/null)" || profile=""
	if [[ -z $profile ]]; then
		printf 'battery: could not read active power profile\n' >&2
		profile="unknown"
	fi
	profile_label="$(profile_name "$profile")"

	if ! info="$(battery_info 2>&1)"; then
		printf 'battery: could not read battery information: %s\n' "$info" >&2
		info=""
	fi
	percentage="$(upower_field percentage "$info")"
	state="$(upower_field state "$info")"
	[[ -n $percentage ]] || percentage="?"
	case "$state" in
		fully-charged) state_label="Fully charged" ;;
		charging|pending-charge) state_label="Charging" ;;
		discharging|pending-discharge) state_label="Discharging" ;;
		*) state_label="Battery status unavailable" ;;
	esac

	case "$profile" in
		power-saver) active=0 ;;
		balanced)    active=1 ;;
		performance) active=2 ;;
	esac

	printf '\0prompt\x1f%s\n' "$percentage"
	printf '\0message\x1fPower profile: %s · %s\n' "$profile_label" "$state_label"
	printf '\0active\x1f%s\n' "$active"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'

	row power-saver feather
	row balanced balanced
	row performance performance
	row battery-remaining battery-half
	row battery-health battery-health
	row battery-diagnostic settings
}

if [[ -n ${ROFI_RETV:-} ]]; then
	[[ $ROFI_RETV == 1 ]] && do_action "${1:-}"
	print_menu
	exit 0
fi

if [[ ${ROFI_FROM_CONTROL_CENTER:-} != 1 ]] && pgrep -x rofi >/dev/null 2>&1; then
	pkill -x rofi
	exit 0
fi

build_icons || exit 1
exec rofi -show battery -modes "battery:$(readlink -f "$0")" \
    -hover-select \
	-show-icons -selected-row 1 -theme "$theme" \
	-me-select-entry '' -me-accept-entry MousePrimary
