#!/usr/bin/env bash
## rofipaper-wallhaven : mode script rofi, recherche Wallhaven (SFW uniquement, sans clé API)
## Dépendances : curl, jq, awww, matugen

set -uo pipefail

# shellcheck source=/dev/null
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/rofipaper-helpers.sh"

API="https://wallhaven.cc/api/v1/search"
CACHE="$cache_dir/wallhaven"
THUMBS="$CACHE/thumbs"
STATE="$CACHE/state"
RESULTS="$CACHE/results.json"
STALE="$CACHE/stale"
DL_DIR="${ROFIPAPER_DL_DIR:-$HOME/Images/Wallpaper}"

# Couleurs des pastilles actives (adapte à ton @accent / @bg)
BADGE_BG="${ROFIPAPER_ACCENT:-#89b4fa}"
BADGE_FG="${ROFIPAPER_ON_ACCENT:-#1e1e2e}"

export THUMBS
mkdir -p "$THUMBS"

notify() { command -v notify-send >/dev/null 2>&1 && notify-send -a rofipaper "$@"; return 0; }

# Notification avec bouton « Open folder » : au clic, ouvre le dossier dans le gestionnaire de fichiers.
# (`-A` implique --wait : bloquant, donc exécuté dans un sous-shell détaché.)
notify_open_folder() {   # notify_open_folder <summary> <body> <folder>
    command -v notify-send >/dev/null 2>&1 || return 0
    (
        action=$(notify-send -a rofipaper -t 8000 -A "open=Open folder" "$1" "$2" 2>/dev/null)
        if [[ $action == open ]]; then
            command -v xdg-open >/dev/null 2>&1 && xdg-open "$3" >/dev/null 2>&1
        fi
    ) >/dev/null 2>&1 &
    return 0
}

fetch_file() {
    curl -fsSL --max-time 120 -o "$2.part" "$1" && mv -f "$2.part" "$2" || { rm -f "$2.part"; return 1; }
}

# Worker en arrière-plan pour apply/download
if [[ ${1:-} == __apply || ${1:-} == __download ]]; then
    action=$1 id=$2 url=$3
    ext=${url##*.}
    mkdir -p "$DL_DIR"
    dest="$DL_DIR/wallhaven-$id.$ext"

    if [[ ! -s $dest ]]; then
        notify -u low -t 2500 "Wallhaven" "Downloading… ($id)"
        if ! fetch_file "$url" "$dest"; then
            notify "Wallhaven" "Download Failed ($id)"
            exit 1
        fi
    fi

    if [[ $action == __apply ]]; then
        notify -u low -t 2500 "Wallhaven" "Wallpaper applied ($id)"
        apply_wallpaper "$dest"
    else
        notify_open_folder "Wallhaven" "Saved : $dest" "$DL_DIR"
    fi
    exit 0
fi

# État persistant
cat_general=1 cat_anime=1 sort=relevance query="" page=1
# shellcheck disable=SC1090
[[ -f $STATE ]] && source "$STATE"

save_state() {
    printf 'cat_general=%q\ncat_anime=%q\nsort=%q\nquery=%q\npage=%q\n' \
        "$cat_general" "$cat_anime" "$sort" "$query" "$page" > "$STATE"
}

esc() { local s=$1; s=${s//&/&amp;}; s=${s//</&lt;}; s=${s//>/&gt;}; printf '%s' "$s"; }

last_page() { jq -r '.meta.last_page // 1' "$RESULTS" 2>/dev/null || echo 1; }

# Pastille : colorée si active, simple texte sinon
badge() {   # badge <actif 0/1> <libellé>
    if [[ $1 == 1 ]]; then
        printf "<span background='%s' foreground='%s'> %s </span>" "$BADGE_BG" "$BADGE_FG" "$2"
    else
        printf ' %s ' "$2"
    fi
}

sort_badge() {  # sort_badge <valeur de tri> <libellé>
    if [[ $sort == "$1" ]]; then badge 1 "$2"; else badge 0 "$2"; fi
}

fetch() {
    local cats="${cat_general}${cat_anime}0" tmp
    local args=(-G -sS --max-time 15 "$API"
        --data-urlencode "q=$query"
        -d "categories=$cats" -d "purity=100"
        -d "sorting=$sort" -d "order=desc" -d "page=$page")
    [[ $sort == toplist ]] && args+=(-d "topRange=1M")

    tmp=$(curl "${args[@]}" 2>/dev/null) || return 1
    jq -e '.data' <<<"$tmp" >/dev/null 2>&1 || return 1
    printf '%s' "$tmp" > "$RESULTS"
}

print_list() {
    local err=${1:-} new_sel=${2:-} msg
    # Tout sur une seule ligne : le protocole script de rofi est orienté ligne
    msg="<b>Categories</b> : $(badge "$cat_general" General)$(badge "$cat_anime" Animes) │ "
    msg+=" <b>Sorting mode</b> : $(sort_badge relevance Relevance)$(sort_badge random Random)$(sort_badge date_added 'Date-added')"
    msg+="$(sort_badge views Views)$(sort_badge favorites Favs)$(sort_badge toplist 'Top list')"
    msg+=" │  <b>Keyword</b> : $(esc "${query:-—}") │ <b>Pages</b> : $page/$(last_page)"
    [[ -n $err ]] && msg+="   │   <span foreground='#ff6666'>$(esc "$err")</span>"

    # Police Pango : appliquée à toute la ligne message
    msg="<span font='JetBrainsMono Nerd Font Bold 11'>${msg}</span>"

    printf '\0markup-rows\x1ftrue\n'
    # Conserver la ligne sélectionnée quand la liste est régénérée (sinon rofi revient en haut).
    printf '\0keep-selection\x1ftrue\n'
    # new-selection : force une ligne précise (0 = premier élément) ; n'agit qu'avec keep-selection.
    [[ -n $new_sel ]] && printf '\0new-selection\x1f%s\n' "$new_sel"
    printf '\0use-hot-keys\x1ftrue\n'
    printf '\0prompt\x1fWallhaven\n'
    printf '\0message\x1f%s\n' "$msg"

    # rofi se ferme si le script ne renvoie aucune ligne : garder une ligne
    if ! jq -e '.data | length > 0' "$RESULTS" >/dev/null 2>&1; then
        printf '%s\0permanent\x1ftrue\n' "No results"
        return 0
    fi

    jq -r '.data[] | "\(.id)\n\(.thumbs.large)"' "$RESULTS" \
        | while read -r id && read -r url; do
              [[ -s $THUMBS/$id.jpg ]] || printf '%s\n%s\n' "$id" "$url"
          done \
        | xargs -r -n2 -P8 sh -c 'curl -fsS --max-time 20 -o "$THUMBS/$0.jpg" "$1" || rm -f "$THUMBS/$0.jpg"'

    jq -r '.data[] | [.id, .resolution, (.favorites | tostring)] | @tsv' "$RESULTS" \
        | while IFS=$'\t' read -r id res fav; do
              printf '%s\0icon\x1f%s\x1finfo\x1f%s\n' "$res · ♥ $fav" "$THUMBS/$id.jpg" "$id"
          done
    return 0
}

refresh() {
    local err=""
    page=1
    save_state
    fetch || err="requête échouée"
    print_list "$err" 0
}

goto_page() {
    local old=$page
    page=$1
    if (( page > old )); then
        notify -u low -t 2500 "Wallhaven" "Loading next page"
    else
        notify -u low -t 2500 "Wallhaven" "Loading previous page"
    fi
    if fetch; then
        save_state
        print_list "" 0
    else
        page=$old
        print_list "requête échouée"
    fi
}

# Changement de filtre : simple refresh, rofi reste ouvert (pas de relaunch)
restart_with_state() {
    refresh
}

launch() {
    local url
    url=$(jq -r --arg id "$2" '.data[] | select(.id == $id) | .path' "$RESULTS" 2>/dev/null | head -n1)
    if [[ -z $url ]]; then
        print_list "image introuvable"
        return
    fi
    setsid -f "$0" "$1" "$2" "$url" >/dev/null 2>&1 </dev/null
    [[ $1 == __download ]] && print_list
    return 0
}

# Routage
find "$THUMBS" -type f -mtime +14 -delete 2>/dev/null || true

retv=${ROFI_RETV:-0}
sel=${1:-}
info=${ROFI_INFO:-}

case $retv in
    0)
        err=""
        if [[ -f $STALE || ! -s $RESULTS ]]; then
            if fetch; then rm -f "$STALE"; else err="Failed request"; fi
        fi
        print_list "$err"
        ;;
    1)
        if [[ -n $info ]]; then launch __apply "$info"; else print_list "Select an image first"; fi
        ;;
    2)  query=$sel; refresh ;;
    10) cat_general=$((1 - cat_general)); (( cat_general + cat_anime )) || cat_general=1; restart_with_state ;;
    11) cat_anime=$((1 - cat_anime));     (( cat_general + cat_anime )) || cat_anime=1;   restart_with_state ;;
    12) sort=relevance;  restart_with_state ;;
    13) sort=random;     restart_with_state ;;
    14) sort=date_added; restart_with_state ;;
    15) sort=views;      restart_with_state ;;
    16) sort=favorites;  restart_with_state ;;
    17) sort=toplist;    restart_with_state ;;
    18)
        if [[ -n $info ]]; then launch __download "$info"; else print_list "Select an image first"; fi
        ;;
    19)
        if (( page > 1 )); then goto_page $((page - 1)); else print_list "First page"; fi
        ;;
    20)
        if (( page < $(last_page) )); then goto_page $((page + 1)); else print_list "Last page"; fi
        ;;
    21) relaunch local ;;
    *)  print_list ;;
esac