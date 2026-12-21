#!/usr/bin/env bash
## pomodoro : minuteur avec menu rofi (style brightness.rasi)
## Usage : pomodoro.sh            ouvre le menu
##         pomodoro.sh <minutes>  lance directement un pomodoro
##         pomodoro.sh stop       arrête le pomodoro en cours
##         pomodoro.sh status     affiche le temps restant
##         pomodoro.sh state      affiche on / off (utilisé par le control-center)
## Dépendances : rofi, notify-send (optionnel : paplay ou pw-play pour le son)

set -uo pipefail

THEME="$HOME/.config/rofi/modules/applets/pomodoro.rasi"

state_dir="${XDG_RUNTIME_DIR:-/tmp}/rofi-pomodoro"
pidfile="$state_dir/pid"
endfile="$state_dir/end"
durfile="$state_dir/duration"
sound="/usr/share/sounds/freedesktop/stereo/complete.oga"

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a pomodoro "$@"; return 0; }

play_sound() {
    [[ -r $sound ]] || return 0
    if command -v paplay >/dev/null 2>&1; then paplay "$sound"
    elif command -v pw-play >/dev/null 2>&1; then pw-play "$sound"
    fi
    return 0
}

# --- Worker en arrière-plan : attend la fin puis notifie -----------------------
if [[ ${1:-} == __wait ]]; then
    secs=$2 label=$3
    mkdir -p "$state_dir"
    echo $$ > "$pidfile"
    sleep "$secs"
    rm -f "$pidfile" "$endfile" "$durfile"
    notify -u critical "Pomodoro finished" "${label} elapsed, take a break!"
    play_sound
    exit 0
fi

# --- Gestion du minuteur ------------------------------------------------------
is_running() {
    local pid end
    [[ -s $pidfile && -s $endfile ]] || return 1
    pid=$(<"$pidfile"); end=$(<"$endfile")
    kill -0 "$pid" 2>/dev/null && (( end > $(date +%s) ))
}

stop_timer() {
    local pid
    if [[ -s $pidfile ]]; then
        pid=$(<"$pidfile")
        # le worker est chef de sa session (setsid) : on tue tout le groupe (dont sleep)
        kill -- "-$pid" 2>/dev/null || kill "$pid" 2>/dev/null || true
    fi
    rm -f "$pidfile" "$endfile" "$durfile"
}

start_timer() {
    # $1 : minutes ("5") ou secondes ("10s")
    local secs label
    if [[ $1 == *s ]]; then
        secs=$((10#${1%s})); label="$secs s"
    else
        secs=$((10#$1 * 60)); label="$((10#$1)) min"
    fi
    stop_timer
    mkdir -p "$state_dir"
    echo $(( $(date +%s) + secs )) > "$endfile"
    echo "$label" > "$durfile"
    setsid -f bash "$(readlink -f "${BASH_SOURCE[0]}")" __wait "$secs" "$label" >/dev/null 2>&1 </dev/null
    notify -u low -t 3000 "Pomodoro started" "$label"
}

remaining_text() {
    local rem=$(( $(<"$endfile") - $(date +%s) ))
    (( rem < 0 )) && rem=0
    printf '%d min %02d s' $((rem / 60)) $((rem % 60))
}

case ${1:-} in
    stop)
        if is_running; then stop_timer; notify -u low -t 2500 "Pomodoro" "Stopped"; fi
        exit 0
        ;;
    state)
        if is_running; then echo on; else echo off; fi
        exit 0
        ;;
    status)
        if is_running; then printf 'In progress: %s (of %s)\n' "$(remaining_text)" "$(<"$durfile")"
        else printf 'No pomodoro running\n'; fi
        exit 0
        ;;
    '' ) ;;
    *)
        if [[ $1 =~ ^[0-9]+s?$ ]] && (( 10#${1%s} >= 1 )); then
            start_timer "$1"
            exit 0
        fi
        printf 'pomodoro: invalid argument: %s\n' "$1" >&2
        exit 1
        ;;
esac

# --- Menu ---------------------------------------------------------------------
durations=(3 5 15 25 30 45)
meta=$(printf '%dmin ' $(seq 1 999); printf '%dsec ' $(seq 1 999))   # texte de recherche invisible (anti-filtrage)

# Extrait un nombre de minutes valide (1..999) d'un texte tapé ("50", "50m", "50 min")
parse_typed() {
    local v=${1//[[:space:]]/}
    v=${v,,}
    local unit=""
    case $v in
        *sec) v=${v%sec}; unit=s ;;
        *s)   v=${v%s}; unit=s ;;
        *)    v=${v%min}; v=${v%m} ;;
    esac
    [[ $v =~ ^[0-9]{1,3}$ ]] && (( 10#$v >= 1 )) && printf '%d%s' $((10#$v)) "$unit"
}

# Toggle : ferme rofi s'il est déjà ouvert (sauf si lancé depuis le control-center)
if [[ ${ROFI_FROM_CONTROL_CENTER:-} != 1 ]] && pgrep -x rofi >/dev/null 2>&1; then
    pkill -x rofi
    exit 0
fi

msg=""
while true; do
    title="Pomodoro"
    bar='"textbox-prompt-colon", "prompt"'
    if is_running; then
        bar+=', "button-stop"'   # Stop visible seulement si un minuteur tourne
        rem=$(( $(<"$endfile") - $(date +%s) ))
        printf -v title '%s · %d:%02d left' "$(<"$durfile")" $((rem / 60)) $((rem % 60))
    fi
    mesg="$msg"

    # Les boutons sont des lignes de la listview (une ligne, 6 colonnes) -> hover-select.
    # -format 'i|f' : index de la ligne choisie | texte tapé dans le champ.
    # Entrée = kb-custom-7 (code 16) pour pouvoir préférer le texte tapé au filtre.
    args=(-dmenu -no-config -theme "$THEME" -p "$title" -format 'i|f'
          -hover-select -me-select-entry '' -me-accept-entry MousePrimary
          -kb-accept-entry 'Control+j,Control+m' -kb-custom-7 'Return,KP_Enter')
    args+=(-theme-str "inputbar { children: [ $bar ]; }")
    [[ -n $mesg ]] && args+=(-mesg "$mesg")

    # Codes de sortie : 10..15 = Alt+1..6 (durées), 16 = Entrée,
    # 17 = bouton Stop (Alt+8),
    # 0 = clic sur une durée / bouton Go / Ctrl+Entrée, 1 = Échap
    # Chaque ligne porte une "meta" invisible contenant tous les nombres 1..999 :
    # quel que soit ce que tu tapes (50, 50m, 50 min), tous les boutons restent affichés.
    out=$(for d in "${durations[@]}"; do printf '%s min\0meta\x1f%s\n' "$d" "$meta"; done | rofi "${args[@]}")
    rc=$?
    idx=${out%%|*}
    typed=${out#*|}

    case $rc in
        10|11|12|13|14|15) min=${durations[rc-10]} ;;
        17)
            if is_running; then stop_timer; notify -u low -t 2500 "Pomodoro" "Stopped"; fi
            msg=""
            continue          # le menu reste ouvert
            ;;
        0|16)
            have_idx=0
            [[ $idx =~ ^[0-9]+$ ]] && (( idx < ${#durations[@]} )) && have_idx=1
            typed_min=$(parse_typed "$typed")
            if (( rc == 0 && have_idx )); then
                min=${durations[idx]}              # clic sur un bouton
            elif [[ -n $typed_min ]]; then
                min=$typed_min                     # valeur tapée (Entrée ou Go)
            elif (( have_idx )) && [[ -z ${typed//[[:space:]]/} ]]; then
                min=${durations[idx]}              # Entrée sur le bouton survolé
            else
                msg="Invalid value: enter minutes (50) or seconds (10s), 1-999"
                continue
            fi
            ;;
        *) exit 0 ;;
    esac

    start_timer "$min"
    exit 0
done