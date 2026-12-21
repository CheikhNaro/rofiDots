#!/usr/bin/env bash
## Menu Wi-Fi : rofi (type-1 / style-2, mode script ROFI_RETV) + nmcli (NetworkManager)

theme="$HOME/.config/rofi/modules/applets/wifi.rasi"
osd_client="$HOME/.config/mango/scripts/swayosd-focused.sh"
state_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-wifi.state"
nets_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-wifi.nets"
scan_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-wifi.scanning"

menu_input() {
	rofi -dmenu -i -theme "$theme" \
		-theme-str 'inputbar { children: [ "textbox-prompt-colon", "prompt", "entry" ]; }' \
		-theme-str 'listview { enabled: false; }' \
		"$@"
}

notify() {
	"$osd_client" --custom-message "Wi-Fi · $1" --custom-icon network-wireless >/dev/null 2>&1 &
}

pango_escape() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

wifi_prompt() {
	if [ "${wifi_state:-}" != "enabled" ]; then
		printf 'Disabled  Not Connected'
	elif [ -n "${connected_ssid:-}" ]; then
		printf 'Enabled  Connected to %s' "$(pango_escape "$connected_ssid")"
	else
		printf 'Enabled  Not Connected'
	fi
}

# Saisie du mot de passe, Alt+v pour afficher / masquer
ask_password() {
	local text="" out code hidden=1
	while true; do
		local args=(
			-p "Password :"
			-l 0
			-format f
			-filter "$text"
			-kb-custom-1 "Alt+v"
			-mesg "Alt+v : show / hide | Enter : validate | Esc : cancel"
		)
		(( hidden )) && args+=(-password)
		out="$(menu_input "${args[@]}" </dev/null)"
		code=$?
		case $code in
			0)  printf '%s' "$out"; return 0 ;;
			10) text="$out"; hidden=$(( 1 - hidden )) ;;
			*)  return 1 ;;
		esac
	done
}

# SSID de la connexion Wi-Fi active (indépendant du cache de scan)
active_ssid() {
	local uuid type
	while IFS=: read -r uuid type; do
		[[ $type == 802-11-wireless ]] || continue
		nmcli -e no -g 802-11-wireless.ssid connection show uuid "$uuid" 2>/dev/null
		return 0
	done < <(nmcli -t -f UUID,TYPE connection show --active 2>/dev/null)
	return 1
}

# UUID du profil enregistré pour un SSID
profile_of() {
	local uuid type
	while IFS=: read -r uuid type; do
		[[ $type == 802-11-wireless ]] || continue
		[[ $(nmcli -e no -g 802-11-wireless.ssid connection show uuid "$uuid" 2>/dev/null) == "$1" ]] &&
			{ echo "$uuid"; return 0; }
	done < <(nmcli -t -f UUID,TYPE connection show 2>/dev/null)
	return 1
}

connect_new() { # $1 = SSID, $2 = sécurité, $3 = yes si réseau caché
	local pass="" uuid
	if [[ -n $2 ]]; then
		pass="$(ask_password "$1")" || return 0
	fi
	notify "Connexion à $1…"
	if printf '%s\n' "$pass" |
		nmcli --ask device wifi connect "$1" hidden "${3:-no}" >/dev/null 2>&1; then
		notify "Connecté à $1"
	else
		uuid="$(profile_of "$1")" && nmcli connection delete uuid "$uuid" >/dev/null 2>&1
		notify "Échec de connexion à $1"
	fi
}

reopen_self() {
	(sleep 0.1; env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$0") >/dev/null 2>&1 &
	exit 0
}

do_action() {
	local choice="$1" state="" ssid="" sec="" inuse="" uuid=""
	[ -f "$state_file" ] && state="$(<"$state_file")"

	# Sous-menu réseau
	if [[ $state == net$'\x1f'* ]]; then
		IFS=$'\x1f' read -r _ ssid sec inuse <<<"$state"
		uuid="$(profile_of "$ssid")"
		case "$choice" in
			*"Se connecter"*)
				notify "Connexion à $ssid…"
				if timeout 12s nmcli connection up uuid "$uuid" >/dev/null 2>&1 ||
					timeout 12s nmcli device wifi connect "$ssid" >/dev/null 2>&1; then
					notify "Connecté à $ssid"
				else
					notify "Échec (essaie Oublier puis reconnecte)"
				fi
				rm -f "$state_file"
				;;
			*"Déconnecter"*)
				nmcli connection down uuid "$uuid" >/dev/null 2>&1 && notify "Déconnecté de $ssid"
				rm -f "$state_file"
				;;
			*"Oublier ce réseau"*)
				nmcli connection delete uuid "$uuid" >/dev/null 2>&1 && notify "$ssid oublié"
				rm -f "$state_file"
				;;
			*"Retour"*)
				rm -f "$state_file"
				;;
		esac
		return
	fi

	# Menu principal
	case "$choice" in
		*"Activer le Wi-Fi"*|*"Enable Wi-Fi"*)
			nmcli radio wifi on >/dev/null 2>&1
			sleep 1.5
			;;
		*"Refresh"*)
			# Scan en arrière-plan : le menu reste ouvert et réactif.
			# À la fin, on envoie la combinaison interne à rofi pour qu'il
			# relance le script (ROFI_RETV=10) et réaffiche la liste à jour.
			if [ ! -f "$scan_file" ]; then
				: > "$scan_file"
				(
					timeout 12s nmcli device wifi list --rescan yes >/dev/null 2>&1
					rm -f "$scan_file"
					pgrep -a -x rofi 2>/dev/null | grep -q -- '-show wifi' &&
						wtype -M ctrl -M alt -M shift -k F11 -m shift -m alt -m ctrl
				) >/dev/null 2>&1 &
			fi
			;;
		*"Disable Wi-Fi"*)
			nmcli radio wifi off >/dev/null 2>&1 && notify "Wi-Fi disabled"
			;;
		*"Hidden Networks"*)
			(
				sleep 0.1
				name="$(menu_input -p "Hidden Network SSID" -l 0 -mesg "Esc : cancel | Enter : validate" </dev/null)"
				[[ -n $name ]] && connect_new "$name" "wpa" yes
				env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$0"
			) >/dev/null 2>&1 &
			exit 0
			;;
		*)
			# Recherche du réseau sélectionné dans la map générée
			local line l_label l_ssid l_sec l_inuse trimmed_choice trimmed_label
			trimmed_choice="${choice#"${choice%%[![:space:]]*}"}"
			while IFS=$'\x1f' read -r l_label l_ssid l_sec l_inuse; do
				trimmed_label="${l_label#"${l_label%%[![:space:]]*}"}"
				if [[ "$l_label" == "$choice" || "$trimmed_label" == "$trimmed_choice" ]]; then
					ssid="$l_ssid"; sec="$l_sec"; inuse="$l_inuse"
					break
				fi
			done < "$nets_file" 2>/dev/null

			[ -n "$ssid" ] || return
			uuid="$(profile_of "$ssid")"
			if [[ -z $uuid ]]; then
				(
					sleep 0.1
					connect_new "$ssid" "$sec"
					env -u ROFI_RETV ROFI_FROM_CONTROL_CENTER=1 "$0"
				) >/dev/null 2>&1 &
				exit 0
			else
				printf 'net\x1f%s\x1f%s\x1f%s\n' "$ssid" "$sec" "$inuse" > "$state_file"
			fi
			;;
	esac
}

print_menu() {
	local wifi_state connected_ssid="" prompt state=""
	wifi_state="$(nmcli radio wifi 2>/dev/null)"
	[ -f "$state_file" ] && state="$(<"$state_file")"

	if [ "$wifi_state" != "enabled" ]; then
		rm -f "$state_file"
		prompt="$(wifi_prompt)"
		printf '\0prompt\x1f%s\n' "$prompt"
		printf '\0message\x1fWi-Fi désactivé\n'
		printf '\0active\x1f\n'
		printf '\0no-custom\x1ftrue\n'
		printf '󰖩  Enable Wi-Fi\n'
		return
	fi

	# Récupère le SSID connecté rapidement
	connected_ssid="$(active_ssid)"
	prompt="$(wifi_prompt)"

	# Sous-menu pour un réseau enregistré
	if [[ $state == net$'\x1f'* ]]; then
		local ssid sec inuse
		IFS=$'\x1f' read -r _ ssid sec inuse <<<"$state"
		printf '\0prompt\x1f%s\n' "$prompt"
		printf '\0message\x1fRéseau : %s\n' "$(pango_escape "$ssid")"
		printf '\0active\x1f\n'
		printf '\0no-custom\x1ftrue\n'
		if [[ $inuse == "*" ]]; then
			printf '󰖪  Déconnecter\n'
		else
			printf '󰖩  Se connecter\n'
		fi
		printf '  Oublier ce réseau\n'
		printf '  Retour\n'
		return
	fi

	local networks labels=() active_rows=() idx mark lock label
	# --rescan no : lecture du cache uniquement, le menu ne bloque jamais
	networks="$(nmcli -t -e yes -f IN-USE,SIGNAL,SECURITY,SSID device wifi list --rescan no 2>/dev/null)"

	labels=("  Refresh" "󰀃  Hidden Networks" "󰖪  Disable Wi-Fi")
	: > "$nets_file"
	unset seen
	declare -A seen=()

	while IFS= read -r row; do
		[[ -z $row ]] && continue
		IFS=: read -r inuse signal sec ssid <<<"$row"
		[[ -z $ssid || -n ${seen["$ssid"]+x} ]] && continue
		seen["$ssid"]=1
		mark=" "; [[ $inuse == "*" ]] && mark=""
		lock="";  [[ -n $sec ]] && lock=" "
		idx=${#labels[@]}
		[[ $inuse == "*" ]] && active_rows+=("$idx")
		local left right pad_len pad
		left="$mark $ssid"
		right="${signal}%${lock}"
		pad_len=$(( 46 - ${#left} - ${#right} ))
		(( pad_len < 2 )) && pad_len=2
		printf -v pad '%*s' "$pad_len" ''
		label="${left}${pad}${right}"
		labels+=("$label")
		printf '%s\x1f%s\x1f%s\x1f%s\n' "$label" "$ssid" "$sec" "$inuse" >> "$nets_file"
	done <<<"$networks"

	printf '\0prompt\x1f%s\n' "$prompt"
	if [ -f "$scan_file" ]; then
		printf '\0message\x1fScan Wi-Fi en cours…\n'
	else
		printf '\0message\x1fClick : Select | Esc : Close\n'
	fi
	printf '\0active\x1f%s\n' "$(IFS=,; echo "${active_rows[*]}")"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0use-hot-keys\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'

	printf '%s\n' "${labels[@]}"
}

# Appelé par rofi (affichage initial puis chaque clic)
if [ -n "$ROFI_RETV" ]; then
	[ "$ROFI_RETV" = 1 ] && do_action "$1"
	print_menu
	exit 0
fi

# Toggle : ferme rofi s'il est déjà ouvert
if [ "${ROFI_FROM_CONTROL_CENTER:-}" != 1 ] && pgrep -x rofi > /dev/null; then
	pkill -x rofi
	exit 0
fi

rm -f "$state_file" "$scan_file"
exec rofi -show wifi -modes "wifi:$(readlink -f "$0")" \
	-theme "$theme" \
	-me-select-entry '' -me-accept-entry MousePrimary \
	-kb-custom-1 "Ctrl+Alt+Shift+F11"