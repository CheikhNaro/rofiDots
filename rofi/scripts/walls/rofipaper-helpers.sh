#!/usr/bin/env bash
## rofipaper-helpers.sh : fonctions partagées (à sourcer, ne pas exécuter)
##   get_current_wallpaper     -> affiche le chemin du fond actuel (awww)
##   apply_wallpaper <image>   -> awww + prism-lock, puis matugen/side-image/sddm en tâche détachée
##   relaunch <local|wallhaven>-> ferme rofi et relance rofipaper dans le mode demandé

cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/rofipaper"
side_image_script="$HOME/.config/rofi/scripts/side-image.sh"
sddm_sync_script="$HOME/.config/matugen/scripts/sddm-pixie-sync.sh"
matugen_user_cfg="$HOME/.config/matugen/config.toml"
prism_cfg="$HOME/.config/prism-lock/config.toml"
transition=3      # durée de la transition awww (s)

mkdir -p "$cache_dir"

_helpers_dir="$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")"

get_current_wallpaper() {
    local q re
    q="$(awww query 2>/dev/null || true)"
    re=$'currently displaying: image: ([^\n]*)'
    if [[ $q =~ $re ]]; then
        printf '%s' "${BASH_REMATCH[1]}"
    fi
    return 0
}

# Relance rofi dans un autre mode (le thème est statique : changer de mode
# ou l'état des boutons demande une nouvelle instance de rofi).
relaunch() {
    local main="${ROFIPAPER_MAIN:-$_helpers_dir/rofipaper.sh}"
    setsid -f env ROFIPAPER_RELAUNCH=1 "$main" "$1" >/dev/null 2>&1 </dev/null
    pkill -x rofi 2>/dev/null || true
}

apply_wallpaper() {
    local orig=$1 mode scheme matugen_cfg wp tmp val req lock

    # Mode clair/sombre
    scheme=$(gsettings get org.gnome.desktop.interface color-scheme 2>/dev/null || true)
    case "$scheme" in
        *light*) mode="light" ;;
        *)       mode="dark" ;;
    esac

    # Config matugen dérivée : set_wallpaper=false (awww s'en charge)
    matugen_cfg="$cache_dir/matugen-rofipaper.toml"
    if [ -r "$matugen_user_cfg" ] && { [ ! -s "$matugen_cfg" ] || [ "$matugen_user_cfg" -nt "$matugen_cfg" ]; }; then
        sed -E 's/^([[:space:]]*set_wallpaper[[:space:]]*=[[:space:]]*).*/\1false/' \
            "$matugen_user_cfg" > "$matugen_cfg"
    fi
    [ -s "$matugen_cfg" ] || matugen_cfg="$matugen_user_cfg"

    # 1. Animation du fond via awww
    awww img --transition-fps 60 --transition-step 90 --transition-duration "$transition" \
        --transition-type grow "$orig"

    # 2. Fond de verrouillage prism-lock (écriture atomique)
    if [ -f "$prism_cfg" ]; then
        wp="$orig"
        case "$wp" in "$HOME"/*) wp="~/${wp#"$HOME"/}" ;; esac
        wp=${wp//\\/\\\\}
        wp=${wp//\"/\\\"}
        tmp=$(mktemp "$prism_cfg.XXXXXX" 2>/dev/null || true)
        if [ -n "$tmp" ]; then
            if val="$wp" awk '
                !done && /^[[:space:]]*wallpaper[[:space:]]*=/ {
                    match($0, /^[[:space:]]*/)
                    print substr($0, 1, RLENGTH) "wallpaper = \"" ENVIRON["val"] "\""
                    done = 1
                    next
                }
                { print }
            ' "$prism_cfg" > "$tmp" && [ -s "$tmp" ]; then
                if cmp -s "$tmp" "$prism_cfg"; then
                    rm -f "$tmp"
                else
                    chmod --reference="$prism_cfg" "$tmp" 2>/dev/null || true
                    mv -f "$tmp" "$prism_cfg"
                fi
            else
                rm -f "$tmp"
            fi
        fi
    fi

    # 3. Worker détaché (coalescent via flock) : side-image, matugen, sddm
    req="$cache_dir/matugen.request"
    lock="$cache_dir/matugen.lock"
    printf '%s\n%s\n' "$orig" "$mode" > "$req"

    setsid -f bash -c '
        req=$1 lock=$2 matugen_cfg=$3 transition=$4 side_image=$5 sddm_sync=$6
        exec 9>"$lock"
        flock 9

        while [ -f "$req" ]; do
            orig=$(sed -n "1p" "$req")
            mode=$(sed -n "2p" "$req")
            rm -f "$req"
            [ -n "$orig" ] || continue
            [ -n "$mode" ] || mode="dark"

            sleep 0.08
            [ -f "$req" ] && continue

            # on attend la fin de la transition awww avant les tâches lourdes
            sleep "$transition"
            sleep 0.2
            [ -f "$req" ] && continue

            [ -f "$side_image" ] && nice -n 10 bash "$side_image" "$orig" >/dev/null 2>&1 || true
            nice -n 19 ionice -c3 /usr/bin/matugen image "$orig" -c "$matugen_cfg" \
                -t scheme-smart -m "$mode" --source-color-index 0 -q >/dev/null 2>&1 || true
            [ -f "$sddm_sync" ] && nice -n 19 ionice -c3 sh "$sddm_sync" "$orig" >/dev/null 2>&1 || true
        done
    ' bash "$req" "$lock" "$matugen_cfg" "$transition" "$side_image_script" "$sddm_sync_script" \
        >/dev/null 2>&1 </dev/null

    return 0
}
