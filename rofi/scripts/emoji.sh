#!/usr/bin/env bash
# ==============================================================================
# rofi-emoji.sh — Sélecteur d'émojis Rofi en grille large avec catégories
# ==============================================================================

# Si rofi est déjà ouvert, appuyer sur le raccourci le ferme (toggle simple et direct)
if pgrep -x rofi > /dev/null; then
    pkill -x rofi
    exit 0
fi

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$DIR/emoji-category.sh"
THEME="$DIR/../modules/applets/emoji.rasi"
SEL_FILE="${XDG_RUNTIME_DIR:-/tmp}/rofi-emoji-selected"
SEL_FINAL="$SEL_FILE.final"

# Copie vers le presse-papiers : wl-copy (wl-clipboard), avec repli sur xclip
clip_copy() {
    if command -v wl-copy >/dev/null 2>&1; then
        wl-copy
    elif command -v xclip >/dev/null 2>&1; then
        xclip -selection clipboard -in
    else
        return 1
    fi
}

rm -f "$SEL_FILE" "$SEL_FINAL"

# Fenêtre active avant l'ouverture de rofi (cible pour le collage automatique)
PREV_ID=$(mmsg get focusing-client 2>/dev/null | jq -r '.id // empty' 2>/dev/null)
FOCUS_BACK=mango
if [[ -z "$PREV_ID" ]] && command -v umbriel >/dev/null 2>&1; then
    PREV_ID=$(umbriel windows --json 2>/dev/null | jq -r '[.[] | select(.active == true)][0].id // empty')
    FOCUS_BACK=umbriel
fi

# Lancement de rofi
rofi \
    -modes ":${SCRIPT} people,󰏩:${SCRIPT} animals,󰾢:${SCRIPT} nature,󰶟:${SCRIPT} food,󰒸:${SCRIPT} activity,󰄋:${SCRIPT} travel,󰌵:${SCRIPT} objects,:${SCRIPT} symbols,:${SCRIPT} flags" \
    -show "" \
    -theme "$THEME" \
    -no-click-to-exit \
    -p ""

# Traitement après fermeture
if [[ -f "$SEL_FILE" ]]; then
    CHOSEN=$(cat "$SEL_FILE")
    rm -f "$SEL_FILE"
    if [[ -n "$CHOSEN" ]]; then
        if printf "%s" "$CHOSEN" | clip_copy; then
            if [[ -f "$SEL_FINAL" && -n "${PREV_ID:-}" ]]; then
                sleep 0.15
                if [[ "$FOCUS_BACK" == mango ]]; then
                    mmsg dispatch "focusid client,$PREV_ID" >/dev/null 2>&1
                elif umbriel windows --json 2>/dev/null | jq -e --arg w "$PREV_ID" 'any(.[]; .id == $w)' >/dev/null; then
                    umbriel msg window-focus "$PREV_ID" 2>/dev/null
                fi
                sleep 0.05
                wtype -M ctrl -k v -m ctrl >/dev/null 2>&1
            fi
        fi
    fi
fi
rm -f "$SEL_FINAL"
