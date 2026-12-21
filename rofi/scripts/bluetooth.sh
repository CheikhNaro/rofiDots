#!/usr/bin/env bash

theme="$HOME/.config/rofi/modules/applets/bluetooth.rasi"
state_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-bluetooth.state"
devices_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-bluetooth.devices"
scan_pid_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-bluetooth-scan.pid"

notify() {
	notify-send -u low "Bluetooth" "$1"
}

# OSD swayosd (pas de notification) : $1 = message, $2 = icône
osd() {
	command -v swayosd-client >/dev/null 2>&1 || return 0
	swayosd-client --custom-message "$1" --custom-icon "$2" >/dev/null 2>&1 &
}

pango_escape() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

valid_mac() {
	[[ $1 =~ ^([[:xdigit:]]{2}:){5}[[:xdigit:]]{2}$ ]]
}

is_mac_like_name() {
	[[ $1 =~ ^([[:xdigit:]]{2}[-:]){5}[[:xdigit:]]{2}$ ]]
}

is_bg_scanning() {
	local pid
	[[ -r $scan_pid_file ]] || return 1
	pid="$(<"$scan_pid_file")"
	[[ $pid =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null
}

start_bg_scan() {
	is_bg_scanning && return 0
	nohup bluetoothctl --timeout 10 scan on >/dev/null 2>&1 &
	printf '%s\n' "$!" > "$scan_pid_file"
}

stop_bg_scan() {
	local pid
	if [[ -r $scan_pid_file ]]; then
		pid="$(<"$scan_pid_file")"
		[[ $pid =~ ^[0-9]+$ ]] && kill "$pid" 2>/dev/null || true
		rm -f -- "$scan_pid_file"
	fi
}

field() {
	awk -F': ' -v key="$1" '
		{
			name = $1
			sub(/^[[:space:]]+/, "", name)
			sub(/[[:space:]]+$/, "", name)
			if (name == key) {
				print substr($0, index($0, ": ") + 2)
				exit
			}
		}
	' <<<"$2"
}

wait_for_power() {
	local desired="$1" controller attempt
	for attempt in {1..20}; do
		controller="$(timeout 1s bluetoothctl show 2>/dev/null)" || controller=""
		[[ $(field Powered "$controller") == "$desired" ]] && return 0
		sleep 0.05
	done
	return 1
}

device_in_list() {
	awk -v mac="$1" 'toupper($2) == toupper(mac) { found = 1 } END { exit !found }' <<<"$2"
}

bt_action() {
	local success="$1" failure="$2" output detail
	shift 2
	if output="$(timeout 20s bluetoothctl "$@" 2>&1)" &&
		! grep -qiE 'Failed|Error|not available|not ready|not authorized' <<<"$output"; then
		[[ -n $success ]] && notify "$success"
		return 0
	fi
	detail="${output%%$'\n'*}"
	[[ -n $detail ]] || detail="Command timed out or was rejected"
	printf 'bluetooth: bluetoothctl %s failed: %s\n' "$*" "$detail" >&2
	notify "$failure: ${detail:0:120}"
	return 1
}

bt_async_action() {
	local pending="$1" success="$2" failure="$3"
	shift 3
	notify "$pending"
	(
		local output detail
		if output="$(timeout 15s bluetoothctl "$@" 2>&1)" &&
			! grep -qiE 'Failed|Error|not available|not ready|not authorized' <<<"$output"; then
			notify "$success"
		else
			detail="${output%%$'\n'*}"
			[[ -n $detail ]] || detail="Command timed out or was rejected"
			printf 'bluetooth: bluetoothctl %s failed: %s\n' "$*" "$detail" >&2
			notify "$failure: ${detail:0:120}"
		fi
	) >/dev/null 2>&1 &
}

lookup_device() {
	local label mac
	[[ -r $devices_file ]] || return 1
	while IFS=$'\x1f' read -r label mac; do
		if [[ $label == "$1" ]]; then
			printf '%s' "$mac"
			return 0
		fi
	done < "$devices_file"
	return 1
}

device_action() {
	local choice="$1" mac="$2"
	valid_mac "$mac" || {
		printf 'bluetooth: invalid device address in applet state\n' >&2
		notify "Invalid Bluetooth address"
		return 1
	}
	case "$choice" in
		*"Connect"*)          bt_async_action "Connecting…" "Connected" "Connection failed" connect "$mac" ;;
		*"Disconnect"*)       bt_async_action "Disconnecting…" "Device disconnected" "Disconnection failed" disconnect "$mac" ;;
		*"Pair"*)             bt_async_action "Pairing… (confirm on device if asked)" "Pairing completed" "Pairing failed" pair "$mac" ;;
		*"Trust device"*)     bt_action "Device trusted" "Trust failed" trust "$mac" ;;
		*"Untrust device"*)   bt_action "Device untrusted" "Update failed" untrust "$mac" ;;
		*"Forget this device"*)
			if bt_action "Device forgotten" "Removal failed" remove "$mac"; then
				rm -f -- "$state_file"
			fi
			;;
		*"Back"*) rm -f -- "$state_file" ;;
	esac
}

do_action() {
	local choice="$1" state mac
	state="$(cat "$state_file" 2>/dev/null)"
	if [[ $state == device:* ]]; then
		device_action "$choice" "${state#device:}"
		return
	fi

	case "$choice" in
	*"Enable Bluetooth"*)
		command -v rfkill >/dev/null 2>&1 && rfkill unblock bluetooth >/dev/null 2>&1 || true
		for _ in {1..20}; do
			timeout 1s bluetoothctl show 2>/dev/null | grep -q '^Controller' && break
			sleep 0.1
		done
		if bt_action "" "Could not enable Bluetooth" power on; then
				if wait_for_power yes; then
					osd "Bluetooth on" bluetooth-active-symbolic
					start_bg_scan
				else
					printf 'bluetooth: controller did not report Powered: yes after power-on\n' >&2
					notify "Bluetooth did not confirm it was enabled"
				fi
			fi
			;;
		*"Disable Bluetooth"*)
			stop_bg_scan
			if bt_action "" "Could not disable Bluetooth" power off; then
				osd "Bluetooth off" bluetooth-disabled-symbolic
				if ! wait_for_power no; then
					printf 'bluetooth: controller did not report Powered: no after power-off\n' >&2
					notify "Bluetooth did not confirm it was disabled"
				fi
				rm -f -- "$state_file"
			fi
			;;
		*"Search for devices"*)
			start_bg_scan
			notify "Scanning for nearby devices…"
			;;
		*"Stop scanning"*)
			stop_bg_scan
			# arrêt de secours si un autre client avait lancé le scan ; l'erreur est sans importance
			timeout 5s bluetoothctl scan off >/dev/null 2>&1 || true
			;;
		*"Refresh"*)
			local controller
			controller="$(timeout 2s bluetoothctl show 2>/dev/null)" || controller=""
			if [[ $(field Discovering "$controller") != yes ]] && ! is_bg_scanning; then
				start_bg_scan
			fi
			;;
		*)
			mac="$(lookup_device "$choice")"
			if valid_mac "$mac"; then
				printf 'device:%s\n' "$mac" > "$state_file"
			else
				printf 'bluetooth: selected device was not in the current list\n' >&2
				notify "Bluetooth device not found"
			fi
			;;
	esac
}

print_device_menu() {
	local mac="$1" info name paired connected trusted
	if ! info="$(timeout 4s bluetoothctl info "$mac" 2>&1)"; then
		printf 'bluetooth: could not read device %s: %s\n' "$mac" "$info" >&2
		printf '\0prompt\x1fBluetooth\n\0message\x1fCould not read this device\n'
		printf '  Back\n'
		return
	fi
	name="$(field Name "$info")"
	[[ -n $name ]] || name="$mac"
	paired="$(field Paired "$info")"
	connected="$(field Connected "$info")"
	trusted="$(field Trusted "$info")"

	printf '\0prompt\x1f%s\n' "$(pango_escape "$name")"
	printf '\0message\x1f%s · %s\n' \
		"$([[ $connected == yes ]] && printf 'Connected' || printf 'Disconnected')" \
		"$([[ $paired == yes ]] && printf 'Paired' || printf 'Not paired')"
	printf '\0active\x1f%s\n' "$([[ $connected == yes ]] && printf '0')"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	if [[ $connected == yes ]]; then
		printf '󰂲  Disconnect\n'
	else
		printf '󰂯  Connect\n'
	fi
	if [[ $paired == yes ]]; then
		printf '  Forget this device\n'
	else
		printf '  Pair device\n'
	fi
	if [[ $trusted == yes ]]; then
		printf '  Untrust device\n'
	else
		printf '  Trust device\n'
	fi
	printf '  Back\n'
}

print_menu() {
	local controller powered discovering all_devices paired_devices connected_devices
	local line mac name safe_name state label idx count=0
	local -a labels active_rows

	if ! controller="$(timeout 2s bluetoothctl show 2>&1)" ||
		[[ ! $controller =~ ^Controller[[:space:]] ]]; then
		printf 'bluetooth: no controller available: %s\n' "${controller:-bluetoothctl timed out}" >&2
		printf '\0prompt\x1fBluetooth off\n\0message\x1fEnable Bluetooth to find devices\n'
		printf '\0no-custom\x1ftrue\n'
		printf '󰂯  Enable Bluetooth\n'
		return
	fi
	powered="$(field Powered "$controller")"
	discovering="$(field Discovering "$controller")"
	if [[ $powered != yes ]]; then
		rm -f -- "$state_file"
		printf '\0prompt\x1fBluetooth off\n'
		printf '\0message\x1fEnable Bluetooth to find devices\n'
		printf '\0no-custom\x1ftrue\n'
		printf '󰂯  Enable Bluetooth\n'
		return
	fi

	state="$(cat "$state_file" 2>/dev/null)"
	if [[ $state == device:* ]] && valid_mac "${state#device:}"; then
		print_device_menu "${state#device:}"
		return
	fi
	rm -f -- "$state_file"

	if ! all_devices="$(timeout 4s bluetoothctl devices 2>&1)"; then
		printf 'bluetooth: could not list devices: %s\n' "$all_devices" >&2
		printf '\0prompt\x1fBluetooth on\n\0message\x1fCould not read the device list\n'
		printf '\0no-custom\x1ftrue\nRefresh\n'
		return
	fi
	if ! paired_devices="$(timeout 4s bluetoothctl devices Paired 2>&1)"; then
		printf 'bluetooth: could not list paired devices: %s\n' "$paired_devices" >&2
		paired_devices=""
	fi
	if ! connected_devices="$(timeout 4s bluetoothctl devices Connected 2>&1)"; then
		printf 'bluetooth: could not list connected devices: %s\n' "$connected_devices" >&2
		connected_devices=""
	fi

	if [[ $discovering == yes ]] || is_bg_scanning; then
		labels=("󰂲  Stop scanning" "  Refresh" "󰂲  Disable Bluetooth")
	else
		labels=("  Search for devices" "  Refresh" "󰂲  Disable Bluetooth")
	fi
	active_rows=()
	: > "$devices_file"

	while IFS= read -r line; do
		[[ $line == Device\ * ]] || continue
		read -r _ mac name <<<"$line"
		valid_mac "$mac" || continue
		state="Available"
		if device_in_list "$mac" "$connected_devices"; then
			state="Connected"
		elif device_in_list "$mac" "$paired_devices"; then
			state="Paired"
		elif [[ -z $name ]] || is_mac_like_name "$name"; then
			continue
		fi
		[[ -n $name ]] || name="$mac"
		safe_name="$(pango_escape "$name")"
		idx=${#labels[@]}
		[[ $state == Connected ]] && active_rows+=("$idx")
		label="󰂯  $safe_name · $state"
		labels+=("$label")
		printf '%s\x1f%s\n' "$label" "$mac" >> "$devices_file"
		count=$((count + 1))
	done <<<"$all_devices"

	printf '\0prompt\x1fBluetooth on\n'
	if (( count == 0 )); then
		if [[ $discovering == yes ]] || is_bg_scanning; then
			printf '\0message\x1fScanning for devices · click Refresh\n'
		else
			printf '\0message\x1fNo named devices found · start a scan\n'
		fi
	else
		printf '\0message\x1fSelect a device to see its actions\n'
	fi
	printf '\0active\x1f%s\n' "$(IFS=,; echo "${active_rows[*]}")"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'
	printf '%s\n' "${labels[@]}"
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

rm -f -- "$state_file" "$devices_file"
exec rofi -show bluetooth -modes "bluetooth:$(readlink -f "$0")" \
    -hover-select \
	-theme "$theme" \
	-me-select-entry '' -me-accept-entry MousePrimary