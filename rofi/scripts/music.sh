#!/usr/bin/env bash

## Rofi : Applet Music (mode script : la fenêtre reste ouverte)
## Ordre des boutons : stop, previous, pause, next, repeat, random

theme="$HOME/.config/rofi/modules/applets/music.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/music-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
cover_cache="${XDG_CACHE_HOME:-$HOME/.cache}/rofi"
fallback_cover="$HOME/.config/rofi/assets/powermenu.jpg"
track_cover=""

# Choix du lecteur : celui qui joue, sinon le dernier utilisé
last_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-music.player"
PLAYER=""
playerctl() { command playerctl -p "${PLAYER:-%any}" "$@"; }

pick_player() {
	local all p last playing=() amberol=""
	last="$(cat "$last_file" 2>/dev/null)"
	mapfile -t all < <(command playerctl -l 2>/dev/null)
	for p in "${all[@]}"; do
		[[ ${p,,} == *amberol* ]] && amberol="$p"
		[ "$(command playerctl -p "$p" status 2>/dev/null)" = "Playing" ] && playing+=("$p")
	done

	if (( ${#playing[@]} )); then
		PLAYER="${playing[0]}"
		for p in "${playing[@]}"; do [[ ${p,,} == *amberol* ]] && PLAYER="$p"; done
		for p in "${playing[@]}"; do [ "$p" = "$last" ] && PLAYER="$p"; done
	else
		PLAYER="${amberol:-${all[0]}}"
		for p in "${all[@]}"; do [ "$p" = "$last" ] && PLAYER="$p"; done
	fi
	[ -n "$PLAYER" ] && printf '%s' "$PLAYER" > "$last_file"
}

fetch_track_cover() {
	local art_url mime uri_path extension tmp
	art_url="$(playerctl metadata mpris:artUrl 2>/dev/null)" || return 0
	[ -n "$art_url" ] || return 0
	case "$art_url" in
		file://*|http://*|https://*) ;;
		*) return 0 ;;
	esac

	mkdir -p "$cover_cache" || {
		printf 'rofi-music: impossible de créer le cache des pochettes\n' >&2
		return 0
	}
	tmp="$(mktemp "$cover_cache/.cover.XXXXXX")" || {
		printf 'rofi-music: impossible de préparer le cache des pochettes\n' >&2
		return 0
	}
	if ! mime="$(command curl --fail --silent --show-error --location \
		--max-time 8 --max-filesize 15M \
		--proto '=http,https,file' --proto-redir '=http,https' \
		--output "$tmp" --write-out '%{content_type}' "$art_url" 2>/dev/null)"; then
		rm -f -- "$tmp"
		printf 'rofi-music: impossible de récupérer la pochette du lecteur actif\n' >&2
		return 0
	fi

	case "${mime%%;*}" in
		image/jpeg|image/jpg|image/pjpeg) extension=jpg ;;
		image/png) extension=png ;;
		image/webp) extension=webp ;;
		image/gif) extension=gif ;;
		image/svg+xml) extension=svg ;;
		*)
			uri_path="${art_url%%\?*}"
			uri_path="${uri_path%%\#*}"
			extension="${uri_path##*.}"
			extension="${extension,,}"
			case "$extension" in
				jpg|jpeg) extension=jpg ;;
				png|webp|gif|svg) ;;
				*)
					rm -f -- "$tmp"
					printf 'rofi-music: format de pochette non pris en charge\n' >&2
					return 0
					;;
			esac
			;;
	esac

	if [ ! -s "$tmp" ]; then
		rm -f -- "$tmp"
		printf 'rofi-music: la pochette récupérée est vide\n' >&2
		return 0
	fi
	track_cover="$cover_cache/current-cover.$extension"
	if ! mv -f -- "$tmp" "$track_cover"; then
		rm -f -- "$tmp"
		printf "rofi-music: impossible d'enregistrer la pochette\n" >&2
		track_cover=""
	fi
}

# notify_msg() {
# 	command -v notify-send > /dev/null || return 0
# notify-send -u low -t 1500 "$1"
# }

notify_track() {
	local track
	track="$(playerctl metadata --format '{{artist}} - {{title}}' 2>/dev/null)"
	[ -n "$track" ] && notify_msg "  $track"
}

build_icons() {
	local fg cached svg
	fg="$(awk '/^[[:space:]]*fg:/ {gsub(/;/, "", $2); print $2}' "$colors_file" 2>/dev/null)"
	fg="${fg:-#ffffff}"
	mkdir -p "$cache_icons"
	cached="$(cat "$cache_icons/.color" 2>/dev/null)"
	for svg in square skip-back play pause skip-forward repeat arrow-right shuffle; do
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg.svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
		fi
	done
	# repeat-one : tracé de feather "repeat" avec un 1 au centre
	cat > "$cache_icons/repeat-one.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="$fg" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/><path d="M11 10h1v4"/></svg>
SVG
	printf '%s' "$fg" > "$cache_icons/.color"
}

play_pause() {
	case "$(playerctl status 2>/dev/null)" in
		"")      notify_msg "  Aucun lecteur ouvert"; return ;;
		Playing) playerctl pause; return ;;
	esac
	playerctl play
	sleep 0.3
	if [ "$(playerctl status 2>/dev/null)" = "Playing" ]; then
		notify_track
	else
		notify_msg "  Charge une piste dans le lecteur"
	fi
}

# Utilise le shuffle du lecteur et vérifie qu'il a bien réagi
toggle_shuffle() {
	local before after
	before="$(playerctl shuffle 2>/dev/null)"
	playerctl shuffle Toggle 2>/dev/null
	sleep 0.3
	after="$(playerctl shuffle 2>/dev/null)"
	if [ -z "$after" ] || [ "$before" = "$after" ]; then
		notify_msg "Ce lecteur ne permet pas de piloter le mode aléatoire"
	fi
}

do_action() {
	case "$1" in
		stop)     playerctl stop ;;
		previous) playerctl prev ;;
		pause)    play_pause ;;
		next)     playerctl next ;;
		repeat)
			case "$(playerctl loop 2>/dev/null)" in
				Playlist) playerctl loop Track ;;
				Track)    playerctl loop None ;;
				*)        playerctl loop Playlist ;;
			esac
			;;
		random)   toggle_shuffle ;;
	esac >/dev/null
	sleep 0.2	# laisse le lecteur mettre son état à jour
}

row() { printf '%s\0icon\x1f%s/%s.svg\n' "$1" "$cache_icons" "$2"; }

# secondes -> m:ss (ou h:mm:ss)
fmt_time() {
	local t=$1
	if (( t >= 3600 )); then
		printf '%d:%02d:%02d' $((t/3600)) $((t%3600/60)) $((t%60))
	else
		printf '%d:%02d' $((t/60)) $((t%60))
	fi
}

track_time() {
	local pos len
	pos="$(playerctl position 2>/dev/null)"; pos="${pos%%[.,]*}"
	len="$(playerctl metadata mpris:length 2>/dev/null)"
	[[ $pos =~ ^[0-9]+$ && $len =~ ^[0-9]+$ ]] || return
	printf '    %s ~ %s' "$(fmt_time "$pos")" "$(fmt_time $((len / 1000000)))"
}

print_menu() {
	local status artist title prompt mesg pause_icon=play repeat_icon=arrow-right active=""
	status="$(playerctl status 2>/dev/null)"
	if [ -z "$status" ]; then
		prompt="Nothing playing ..."
		mesg="Aucun lecteur média actif"
	else
		artist="$(playerctl metadata artist 2>/dev/null)"
		title="$(playerctl metadata title 2>/dev/null)"
		prompt="${artist:-Media}$(track_time)"
		local name="${PLAYER%%.instance*}"
		mesg="${title:+$title :: }$status  [${name##*.}]"
	fi
	# le message est lu comme du markup Pango : on échappe & et <
	mesg="$(printf '%s' "$mesg" | sed 's/&/\&amp;/g; s/</\&lt;/g')"

	[ "$status" = "Playing" ] && pause_icon=pause
	case "$(playerctl loop 2>/dev/null)" in
		Playlist) repeat_icon=repeat;      active=4 ;;
		Track)    repeat_icon=repeat-one; active=4 ;;
	esac
	[ "$(playerctl shuffle 2>/dev/null)" = "On" ] && active="${active:+$active,}5"

	printf '\0prompt\x1f%s\n' "$prompt"
	printf '\0message\x1f%s\n' "$mesg"
	printf '\0active\x1f%s\n' "$active"
	printf '\0keep-selection\x1ftrue\n'
	printf '\0no-custom\x1ftrue\n'

	row stop square
	row previous skip-back
	row pause "$pause_icon"
	row next skip-forward
	row repeat "$repeat_icon"
	row random shuffle
}

# Appelé par rofi (affichage initial puis chaque clic)
if [ -n "$ROFI_RETV" ]; then
	pick_player
	[ "$ROFI_RETV" = 1 ] && do_action "$1"
	print_menu
	exit 0
fi

# Lancement depuis le terminal ou le raccourci
if [ "${ROFI_FROM_CONTROL_CENTER:-}" != 1 ] && pgrep -x rofi > /dev/null; then
	pkill -x rofi
	exit 0
fi

build_icons
pick_player
fetch_track_cover
cover="${track_cover:-$fallback_cover}"
exec rofi -show music -modes "music:$(readlink -f "$0")" \
    -hover-select \
	-show-icons -selected-row 2 -theme "$theme" \
	-theme-str "inputbar { background-image: url(\"$cover\", width); }" \
	-me-select-entry '' -me-accept-entry MousePrimary
