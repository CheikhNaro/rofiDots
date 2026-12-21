#!/usr/bin/env bash
## rofipaper : lanceur principal
## Usage : rofipaper.sh [local|wallhaven]   (défaut : local)
##
## Un mode = une instance de rofi. Le thème rofi est statique : ici on ne
## colore que le bouton de l'onglet actif (Local / Wallhaven). Les filtres
## Wallhaven (catégories, tri) sont affichés dans la barre de message de rofi,
## mise à jour en temps réel sans fermer la fenêtre.
## Changer d'onglet (Local <-> Wallhaven) relance rofi (voir relaunch()).
 
set -euo pipefail
 
SCRIPTS_DIR="$HOME/.config/rofi/scripts/walls"
THEME="$HOME/.config/rofi/modules/applets/rofipaper.rasi"
 
export ROFIPAPER_MAIN
ROFIPAPER_MAIN="$(readlink -f "${BASH_SOURCE[0]}")"
 
MODE="${1:-local}"
case "$MODE" in local|wallhaven) ;; *) MODE=local ;; esac
 
# S'assurer que les scripts existent et sont exécutables
for f in rofipaper-helpers.sh rofipaper-local.sh rofipaper-wallhaven.sh; do
    [[ -f "$SCRIPTS_DIR/$f" ]] || { printf 'rofipaper: manquant: %s\n' "$SCRIPTS_DIR/$f" >&2; exit 1; }
    [[ -x "$SCRIPTS_DIR/$f" ]] || chmod +x "$SCRIPTS_DIR/$f" 2>/dev/null || true
done
 
if [[ "${ROFIPAPER_RELAUNCH:-}" == 1 ]]; then
    # relance interne : on attend que l'ancien rofi soit mort
    unset ROFIPAPER_RELAUNCH
    for _ in $(seq 1 40); do
        pgrep -x rofi >/dev/null 2>&1 || break
        sleep 0.05
    done
elif [[ "${ROFI_FROM_CONTROL_CENTER:-}" != 1 ]] && pgrep -x rofi >/dev/null 2>&1; then
    # Toggle : ferme rofi s'il est déjà ouvert (sauf depuis control-center)
    pkill -x rofi
    for _ in $(seq 1 10); do
        pgrep -x rofi >/dev/null 2>&1 || break
        sleep 0.05
    done
    exit 0
fi
 
# Flush filesystem (au cas où un éditeur vient de sauvegarder)
sync
 
# ---------------------------------------------------------------------------
#  Thème dynamique (-theme-str)
# ---------------------------------------------------------------------------
ON='background-color: @accent; border-color: @accent; text-color: @bg;'
 
# Désactive les raccourcis par défaut de rofi (Alt+1, Alt+2, ...) liés aux
# kb-custom-N. Les boutons gardent leur action : seul le clavier est coupé.
# (si un bouton ne réagit plus, supprime ce bloc et les "${kb_off[@]}" plus bas)
kb_off=()
for n in $(seq 1 13); do kb_off+=("-kb-custom-$n" ""); done
 
if [[ "$MODE" == local ]]; then
    ts=$'mainbox {\n    children: [ "inputbar", "listview" ];\n}\n'
    ts+=$'inputbar {\n    children: [ "button-local", "button-wallhaven", "entry" ];\n}\n'
    ts+="button-local { $ON }"$'\n'
 
    # Présélection du fond actuel (même tri que rofipaper-local.sh)
    # shellcheck source=/dev/null
    source "$SCRIPTS_DIR/rofipaper-helpers.sh"
    mapfile -d '' -t _wps < <(
        find "$HOME/Images/Wallpaper" -maxdepth 1 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
            -o -iname '*.webp' -o -iname '*.avif' \) -print0 |
            sort -z -f
    )
    _cur="$(get_current_wallpaper)"
    sel_args=()
    if [[ -n "$_cur" ]]; then
        for i in "${!_wps[@]}"; do
            if [[ "${_wps[i]}" == "$_cur" ]]; then
                sel_args=(-selected-row "$i")
                break
            fi
        done
    fi
 
    exec rofi \
        -show "Local" \
        -modes "Local:$SCRIPTS_DIR/rofipaper-local.sh" \
        -theme "$THEME" \
        -theme-str "$ts" \
        -no-config \
        -show-icons \
        -markup-rows \
        -i \
        -matching normal \
        -me-select-entry '' \
        -me-accept-entry MousePrimary \
        "${kb_off[@]}" \
        "${sel_args[@]}"
fi
 
# --- Wallhaven : seul le bouton de l'onglet est coloré (statique) ---
ts="button-wallhaven { $ON }"$'\n'
 
# Un clic applique la vignette (-me-select-entry '' + MousePrimary = accept)
exec rofi \
    -show "Wallhaven" \
    -modes "Wallhaven:$SCRIPTS_DIR/rofipaper-wallhaven.sh" \
    -theme "$THEME" \
    -theme-str "$ts" \
    -no-config \
    -show-icons \
    -markup-rows \
    -i \
    -matching normal \
    "${kb_off[@]}" \
    -me-select-entry '' \
    -me-accept-entry MousePrimary
 