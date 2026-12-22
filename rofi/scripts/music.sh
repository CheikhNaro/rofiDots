#!/usr/bin/env bash

## Rofi: Music applet (script mode: window stays open)
## Button order: add, previous, pause, next, repeat, random

theme="$HOME/.config/rofi/modules/applets/music.rasi"
src_icons="$HOME/.config/rofi/assets/feather-icons"
cache_icons="${XDG_CACHE_HOME:-$HOME/.cache}/rofi/music-icons"
colors_file="$HOME/.config/rofi/colors.rasi"
cover_cache="${XDG_CACHE_HOME:-$HOME/.cache}/rofi"
fallback_cover="$HOME/.config/rofi/assets/powermenu.jpg"
track_cover=""

# Player choice: a local player always comes before the browser
last_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-music.player"
PLAYER=""
playerctl() { command playerctl -p "${PLAYER:-%any}" "$@"; }

# The higher the score, the higher the player priority
score_player() {
	local p=$1 score=0
	case "${p,,}" in
		firefox*|chromium*|chrome*|google-chrome*|brave*|vivaldi*|opera*|edge*|msedge*|librewolf*|zen*|floorp*|qutebrowser*|epiphany*|plasma-browser*|kdeconnect*) ;;
		*) score=100 ;;	# local player
	esac
	[ "$(command playerctl -p "$p" status 2>/dev/null)" = "Playing" ] && (( score += 10 ))
	[ "$p" = "$2" ] && (( score += 2 ))	# last used
	[[ ${p,,} == *amberol* ]] && (( score += 1 ))
	echo "$score"
}

pick_player() {
	local p last score best=-1
	last="$(cat "$last_file" 2>/dev/null)"
	PLAYER=""
	while read -r p; do
		# playerctld is only a relay: it would mirror the browser
		[[ -z $p || $p == playerctld ]] && continue
		score="$(score_player "$p" "$last")"
		(( score > best )) && { best=$score; PLAYER="$p"; }
	done < <(command playerctl -l 2>/dev/null)
	[ -n "$PLAYER" ] && printf '%s' "$PLAYER" > "$last_file"
}

fetch_track_cover() {
	local art_url mime uri_path extension tmp
	art_url="$(playerctl metadata mpris:artUrl 2>/dev/null)" || return 0
	[ -n "$art_url" ] || return 0
	case "$art_url" in
		file://*|http://*|https://*) ;;
		data:image/*\;base64,*)
			mkdir -p "$cover_cache"
			track_cover="$cover_cache/current-cover.img"
			printf '%s' "${art_url#*,}" | base64 -d > "$track_cover" 2>/dev/null || track_cover=""
			return 0 ;;
		*) return 0 ;;
	esac

	mkdir -p "$cover_cache" || {
		printf 'rofi-music: could not create the album art cache\n' >&2
		return 0
	}
	tmp="$(mktemp "$cover_cache/.cover.XXXXXX")" || {
		printf 'rofi-music: could not prepare the album art cache\n' >&2
		return 0
	}
	if ! mime="$(command curl --fail --silent --show-error --location \
		--max-time 8 --max-filesize 15M \
		--proto '=http,https,file' --proto-redir '=http,https' \
		--output "$tmp" --write-out '%{content_type}' "$art_url" 2>/dev/null)"; then
		rm -f -- "$tmp"
		printf 'rofi-music: could not fetch the active player album art\n' >&2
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
					printf 'rofi-music: unsupported album art format\n' >&2
					return 0
					;;
			esac
			;;
	esac

	if [ ! -s "$tmp" ]; then
		rm -f -- "$tmp"
		printf 'rofi-music: fetched album art is empty\n' >&2
		return 0
	fi
	track_cover="$cover_cache/current-cover.$extension"
	if ! mv -f -- "$tmp" "$track_cover"; then
		rm -f -- "$tmp"
		printf "rofi-music: could not save the album art\n" >&2
		track_cover=""
	fi
}

notify_msg() {
	command -v notify-send > /dev/null || return 0
	notify-send -u low -t 1500 "$1"
}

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
	for svg in skip-back play pause skip-forward repeat arrow-right shuffle; do
		if [ "$cached" != "$fg" ] || [ ! -f "$cache_icons/$svg.svg" ]; then
			sed "s/currentColor/$fg/g" "$src_icons/$svg.svg" > "$cache_icons/$svg.svg"
		fi
	done
	# repeat-one: feather "repeat" path with a 1 in the center
	cat > "$cache_icons/repeat-one.svg" <<SVG
<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="$fg" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><polyline points="17 1 21 5 17 9"/><path d="M3 11V9a4 4 0 0 1 4-4h14"/><polyline points="7 23 3 19 7 15"/><path d="M21 13v2a4 4 0 0 1-4 4H3"/><path d="M11 10h1v4"/></svg>
SVG
	# add button icon
	printf '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="%s" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M22 19a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h5l2 3h9a2 2 0 0 1 2 2zM12 11v6M9 14h6"/></svg>' "$fg" > "$cache_icons/add.svg"
	printf '%s' "$fg" > "$cache_icons/.color"
}

play_pause() {
	case "$(playerctl status 2>/dev/null)" in
		"")      [ -s "$playlist" ] && start_mpv; return ;;
		Playing) playerctl pause; return ;;
	esac
	playerctl play
	sleep 0.3
	if [ "$(playerctl status 2>/dev/null)" = "Playing" ]; then
		notify_track
	else
		notify_msg "  Load a track in the player"
	fi
}

# Uses the player shuffle and checks that it responded
toggle_shuffle() {
	local before after
	before="$(playerctl shuffle 2>/dev/null)"
	playerctl shuffle Toggle 2>/dev/null
	sleep 0.3
	after="$(playerctl shuffle 2>/dev/null)"
	if [ -z "$after" ] || [ "$before" = "$after" ]; then
		notify_msg "This player does not support controlling shuffle mode"
	fi
}

# ---------- Local playback (mpv) and music selection ----------
playlist="$cover_cache/music.m3u"
pid_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-music.mpv"

# System music folder (whatever the language), otherwise common names
find_music_dir() {
	local d
	d="$(xdg-user-dir MUSIC 2>/dev/null)"
	[[ -d $d && ${d%/} != "$HOME" ]] && { echo "$d"; return; }
	for d in "$HOME/Music" "$HOME/Musique"; do
		[ -d "$d" ] && { echo "$d"; return; }
	done
	echo "$HOME"
}

find_audio() {	# all audio files in a file or folder
	find -L "$1" -type f \( -iname '*.mp3' -o -iname '*.ogg' -o -iname '*.opus' \
		-o -iname '*.flac' -o -iname '*.m4a' -o -iname '*.wav' \) -print0 | sort -zV
}

start_mpv() {	# plays the playlist, replacing the previously launched mpv
	local old p i
	command -v mpv >/dev/null || { notify-send "Music" "Install mpv and mpv-mpris"; return 1; }
	old="$(cat "$pid_file" 2>/dev/null)"
	[ -n "$old" ] && [ "$(cat "/proc/$old/comm" 2>/dev/null)" = mpv ] && kill "$old"
	# some distributions (Void...) install mpris.so outside the folders
	# automatically loaded by mpv: load it explicitly then
	local plugin=()
	if [ ! -e /etc/mpv/scripts/mpris.so ] && [ ! -e "${XDG_CONFIG_HOME:-$HOME/.config}/mpv/scripts/mpris.so" ]; then
		for p in /usr/lib/mpv-mpris/mpris.so /usr/lib64/mpv-mpris/mpris.so /usr/lib/mpv/mpris.so /usr/lib64/mpv/mpris.so; do
			[ -e "$p" ] && { plugin=(--script="$p"); break; }
		done
	fi
	setsid mpv "${plugin[@]}" --no-video --force-window=no --no-terminal --playlist="$playlist" >/dev/null 2>&1 &
	printf '%s' "$!" > "$pid_file"
	for i in {1..20}; do
		sleep 0.2
		p="$(command playerctl -l 2>/dev/null | grep -m1 '^mpv')" || continue
		printf '%s' "$p" > "$last_file"
		return 0
	done
	notify-send "Music" "mpv is not controllable: check that mpv-mpris is installed"
}

# ---------- Browser (script mode: window stays open) ----------
dir_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-music.dir"
sel_file="${XDG_RUNTIME_DIR:-/tmp}/rofi-music.sel"

is_selected() { grep -qxF -- "$1" "$sel_file" 2>/dev/null; }

toggle_selected() {
	if is_selected "$1"; then
		grep -vxF -- "$1" "$sel_file" > "$sel_file.tmp"
		mv -f -- "$sel_file.tmp" "$sel_file"
	else
		printf '%s\n' "$1" >> "$sel_file"
	fi
}

entry() { printf '%s\0info\x1f%s\n' "$1" "$2"; }	# label, action or path

print_browser() {
	local dir p label box count
	dir="$(cat "$dir_file")"
	count="$(grep -c . "$sel_file" 2>/dev/null)"

	printf '\0prompt\x1fMusic\n'
	printf '\0message\x1f%s\n' "$(printf '%s' "$dir" | sed 's/&/\&amp;/g; s/</\&lt;/g')"
	printf '\0no-custom\x1ftrue\n'
	printf '\0keep-selection\x1f%s\n' "${1:-false}"

	entry "▶  Play selection (${count:-0})" play
	if is_selected "$dir"; then entry "  All this folder (checked)" mark
	else entry "󰝣  Check this entire folder" mark; fi
	entry "󰁭  Parent folder" up

	shopt -s nullglob nocasematch
	for p in "${dir%/}"/*/; do
		p="${p%/}"; label="󰉋  ${p##*/}/"
		is_selected "$p" && label="$label "
		entry "$label" "$p"
	done
	for p in "${dir%/}"/*; do
		[[ -f $p && $p =~ \.(mp3|ogg|opus|flac|m4a|wav)$ ]] || continue
		box="󰝣"; is_selected "$p" && box=""
		entry "$box  ${p##*/}" "$p"
	done
	shopt -u nullglob nocasematch
}

# Handles a click; the list is then redisplayed in the same window
browse_action() {
	local dir keep=true
	dir="$(cat "$dir_file")"
	case "$ROFI_INFO" in
		play)
			if [ -s "$sel_file" ]; then
				# no output: rofi closes, playback starts separately
				env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA -u ROFI_MUSIC_BROWSE \
					setsid -f "$self" --play >/dev/null 2>&1
				return
			fi ;;
		mark) toggle_selected "$dir" ;;
		up)   dirname "$dir" > "$dir_file"; keep=false ;;
		*)    if [ -d "$ROFI_INFO" ]; then
		          printf '%s\n' "$ROFI_INFO" > "$dir_file"; keep=false
		      else
		          toggle_selected "$ROFI_INFO"
		      fi ;;
	esac
	print_browser "$keep"
}

open_browser() {
	local dir
	dir="$(find_music_dir)"
	printf '%s\n' "$dir" > "$dir_file"
	: > "$sel_file"
	ROFI_MUSIC_BROWSE=1 exec rofi -show music -modes "music:$self" -i \
		-me-select-entry '' -me-accept-entry MousePrimary -theme "$theme" \
		-theme-str 'mainbox { children: [ "inputbar", "message", "listview" ]; }
			inputbar { background-image: none; background-color: @bg-alt; padding: 6px; spacing: 10px;
				border: 2px solid; border-color: @accent; border-radius: 10px;
				children: [ "textbox-prompt-colon", "entry" ]; }
			textbox-prompt-colon { str: "󰍉"; expand: false; width: 44px; padding: 8px 0px; border-radius: 8px;
				background-color: @accent; text-color: @bg; horizontal-align: 0.5; vertical-align: 0.5; }
			entry { expand: true; padding: 8px 4px; font: "JetBrainsMono Nerd Font 14"; vertical-align: 0.5;
				background-color: transparent; text-color: @fg; cursor: text;
				placeholder: "Search a file or a folder ..."; placeholder-color: @fg; }
			listview { columns: 1; lines: 12; spacing: 4px; fixed-height: false; scrollbar: false; }
			element { padding: 6px 10px; children: [ "element-text" ]; }
			element-text { font: "JetBrainsMono Nerd Font Bold 14"; background-color: transparent; text-color: inherit; }'
}

play_selection() {
	local p
	mkdir -p "$cover_cache"
	while IFS= read -r p; do
		find_audio "$p"
	done < <(sort -V "$sel_file") | tr '\0' '\n' | awk '!seen[$0]++' > "$playlist"
	if [ ! -s "$playlist" ]; then
		notify-send "Music" "No audio files found"
		return 1
	fi
	start_mpv
}

do_action() {
	case "$1" in
		add)
			# exit without printing anything: rofi closes, then the browser opens
			env -u ROFI_RETV -u ROFI_INFO -u ROFI_DATA \
				setsid -f "$self" --browse >/dev/null 2>&1
			exit 0 ;;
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
	sleep 0.2	# let the player update its state
}

row() { printf '%s\0icon\x1f%s/%s.svg\n' "$1" "$cache_icons" "$2"; }

# seconds -> m:ss (or h:mm:ss)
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
		mesg="No active media player"
		# explains why music launched here does not show up
		local pid
		pid="$(cat "$pid_file" 2>/dev/null)"
		if ! command -v playerctl >/dev/null; then
			mesg="Install playerctl"
		elif [ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = mpv ]; then
			mesg="mpv plays without MPRIS: install mpv-mpris"
		fi
	else
		artist="$(playerctl metadata artist 2>/dev/null)"
		title="$(playerctl metadata title 2>/dev/null)"
		prompt="${artist:-Media}$(track_time)"
		local name="${PLAYER%%.instance*}"
		mesg="${title:+$title :: }$status  [${name##*.}]"
	fi
	# the message is read as Pango markup: escape & and <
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

	row add add
	row previous skip-back
	row pause "$pause_icon"
	row next skip-forward
	row repeat "$repeat_icon"
	row random shuffle
}

self="$(readlink -f "$0")"

# Called by rofi (initial display then each click)
if [ -n "$ROFI_RETV" ]; then
	if [ "${ROFI_MUSIC_BROWSE:-}" = 1 ]; then
		if [ "$ROFI_RETV" = 1 ]; then browse_action; else print_browser; fi
		exit 0
	fi
	pick_player
	[ "$ROFI_RETV" = 1 ] && do_action "$1"
	print_menu
	exit 0
fi

# Music browser (launched by the button, once the applet closes)
if [ "$1" = --browse ]; then
	# wait for the applet to close (2 s maximum)
	for _ in {1..20}; do pgrep -x rofi >/dev/null || break; sleep 0.1; done
	open_browser
fi

if [ "$1" = --play ]; then
	play_selection
	exit
fi

# Launch from the terminal or shortcut
if [ "${ROFI_FROM_CONTROL_CENTER:-}" != 1 ] && pgrep -x rofi > /dev/null; then
	pkill -x rofi
	exit 0
fi

build_icons
pick_player
fetch_track_cover
cover="${track_cover:-$fallback_cover}"
exec rofi -show music -modes "music:$self" \
    -hover-select \
	-show-icons -selected-row 2 -theme "$theme" \
	-theme-str "inputbar { background-image: url(\"$cover\", width); }" \
	-me-select-entry '' -me-accept-entry MousePrimary