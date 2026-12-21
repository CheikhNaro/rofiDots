#!/usr/bin/env bash
# Enregistrement d'écran autonome (gpu-screen-recorder), sans framework externe.
# Usage : screen-recorder.sh [toggle|start|stop|status]

runtime="${XDG_RUNTIME_DIR:-/tmp}/rofi-screen-recorder-${UID}"
pidfile="$runtime/pid"
outfile="$runtime/output"
logdir="${XDG_STATE_HOME:-$HOME/.local/state}/screen-recorder"
logfile="$logdir/gpu-screen-recorder.log"
outdir="$HOME/Vidéos/ScreenRecords"
osd_client="$HOME/.config/mango/scripts/swayosd-focused.sh"

notify() {
	local osd_message="${1:-}"
	[[ $osd_message == "-u" ]] && osd_message="${2:-}"
	"$osd_client" --custom-message "$osd_message" --custom-icon media-record
	pgrep -x swaync >/dev/null 2>&1 || return 0
	command -v notify-send >/dev/null 2>&1 || return 0
	notify-send -a "Enregistrement d'écran" "$@" >/dev/null 2>&1 || true
}

# Notification de fin avec bouton : notify-send attend le clic.
notify_saved() {
	local out="$1" action
	"$osd_client" --custom-message "Enregistrement sauvegardé" --custom-icon media-record
	pgrep -x swaync >/dev/null 2>&1 || return 0
	command -v notify-send >/dev/null 2>&1 || return 0
	action="$(notify-send -a "Screen Recorder" -A "open=Open folder" \
		"Screen Recording Saved" "$out" 2>/dev/null)" || return 0
	if [ "$action" = open ]; then
		xdg-open "$(dirname "$out")" >/dev/null 2>&1 &
	fi
}

active_pid() {
	[ -s "$pidfile" ] || return 1
	local pid
	pid="$(cat "$pidfile" 2>/dev/null)"
	[[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null || return 1
	printf '%s' "$pid"
}

focused_monitor() {
	local monitor
	monitor="$(mmsg get last_open_surface 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)"
	[ -n "$monitor" ] || monitor="$(mmsg get cursorpos 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)"
	[ -n "$monitor" ] || monitor="$(mmsg get focusing-client 2>/dev/null | jq -r '.monitor // empty' 2>/dev/null)"
	[ -n "$monitor" ] || monitor="$(gpu-screen-recorder --list-monitors 2>/dev/null | head -n1 | cut -d'|' -f1)"
	printf '%s' "$monitor"
}

start_recording() {
	active_pid >/dev/null && return 0
	local target="${1:-screen}" geom="${2:-}"
	if ! command -v gpu-screen-recorder >/dev/null 2>&1; then
		notify -u critical "Échec de l'enregistrement" "gpu-screen-recorder introuvable"
		return 1
	fi
	local window
	if [ "$target" = "region" ]; then
		if [[ ! "$geom" =~ ^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$ ]]; then
			notify -u critical "Échec de l'enregistrement" "Zone de capture invalide : $geom"
			return 1
		fi
		window="region"
	else
		window="${2:-$(focused_monitor)}"
	fi
	if [ -z "$window" ]; then
		notify -u critical "Screen recording failed" "Unable to detect the active screen"
		return 1
	fi
	mkdir -p "$outdir" "$runtime" "$logdir"
	local out="$outdir/recording_$(date +%Y%m%d_%H%M%S).mp4"
	printf '=== gpu-screen-recorder recording %s ===\n' "$(date '+%Y-%m-%d %H:%M:%S')" > "$logfile"
	rm -f "$pidfile" "$outfile"
	if [ "$window" = "region" ]; then
		setsid -f "$0" _run region "$out" "$geom" >/dev/null 2>&1 </dev/null
	else
		setsid -f "$0" _run "$window" "$out" >/dev/null 2>&1 </dev/null
	fi
	local _
	for _ in $(seq 1 40); do
		[ -s "$pidfile" ] && break
		sleep 0.05
	done
	notify "Recording in progress ..."
}

stop_recording() {
	local pid out
	pid="$(active_pid)" || return 0
	out="$(cat "$outfile" 2>/dev/null)"
	kill -INT "$pid" 2>/dev/null || true
	rm -f "$pidfile" "$outfile"
	setsid -f "$0" _kill "$pid" >/dev/null 2>&1 </dev/null
}

run_recorder() {
	local window="$1" out="$2" region="${3:-}" child rc
	mkdir -p "$runtime" "$logdir"
	local extra=()
	[ -n "$region" ] && extra=(-region "$region")
	gpu-screen-recorder -w "$window" "${extra[@]}" -fm vfr -f 60 -k h264 \
		-ac opus -a default_output -bm qp -ffmpeg-video-opts qp=25 \
		-cursor yes -cr full -v no -o "$out" >>"$logfile" 2>&1 &
	child=$!
	printf '%s' "$child" >"$pidfile.tmp" && mv -f "$pidfile.tmp" "$pidfile"
	printf '%s' "$out" >"$outfile.tmp" && mv -f "$outfile.tmp" "$outfile"
	wait "$child" 2>/dev/null
	rc=$?
	sleep 0.3
	[ "$(cat "$pidfile" 2>/dev/null)" = "$child" ] && rm -f "$pidfile" "$outfile"
	if [ -s "$out" ]; then
		notify_saved "$out"
	else
		notify -u critical "Échec de l'enregistrement" "gpu-screen-recorder closed without saving (code $rc)."
	fi
}

case "${1:-toggle}" in
	_run)    run_recorder "$2" "$3" "${4:-}" ;;
	_kill)   sleep 3; kill -0 "$2" 2>/dev/null && kill -KILL "$2" 2>/dev/null || true ;;
	start)   start_recording "$2" "$3" ;;
	stop)    stop_recording ;;
	toggle)  if active_pid >/dev/null; then stop_recording; else start_recording; fi ;;
	status)  if active_pid >/dev/null; then echo recording; else echo idle; fi ;;
	*)       echo "Usage : ${0##*/} [toggle|start|stop|status]" >&2; exit 2 ;;
esac