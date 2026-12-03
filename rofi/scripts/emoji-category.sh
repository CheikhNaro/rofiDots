#!/usr/bin/env bash
# ==============================================================================
# emoji-category.sh — Script mode Rofi pour une catégorie d'émojis
# Gère la sélection simple (colle et quitte) et multiple (Shift pour accumuler)
# ==============================================================================

CATEGORY="$1"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CAT_FILE="$DIR/../assets/emoji-categories/${CATEGORY}.txt"
SEL_FILE="${XDG_RUNTIME_DIR:-/tmp}/rofi-emoji-selected"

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

if [[ "$ROFI_RETV" -eq 1 ]]; then
    # Sélection finale normale (sans Shift) : enregistre, marque pour le collage
    # automatique, et quitte rofi immédiatement
    SELECTED="$2"
    if [[ -n "$SELECTED" ]]; then
        printf "%s" "$SELECTED" >> "$SEL_FILE"
        : > "$SEL_FILE.final"
    fi
    exit 0
elif [[ "$ROFI_RETV" -eq 2 || "$ROFI_RETV" -ge 10 ]]; then
    # Sélection avec Shift : accumule l'émoji dans le buffer sans fermer
    SELECTED="$2"
    if [[ -n "$SELECTED" ]]; then
        printf "%s" "$SELECTED" >> "$SEL_FILE"
        clip_copy < "$SEL_FILE" 2>/dev/null
    fi
fi

# Activer les raccourcis personnalisés et maintenir la position et le filtre
echo -en "\0use-hot-keys\x1ftrue\n"
echo -en "\0keep-selection\x1ftrue\n"
echo -en "\0keep-filter\x1ftrue\n"

# Si des émojis sont déjà accumulés (via Shift), on affiche la bannière d'information
if [[ -f "$SEL_FILE" && -s "$SEL_FILE" ]]; then
    ACC=$(cat "$SEL_FILE")
    echo -en "\0message\x1fSélectionnés : ${ACC}   (Shift+Clic pour ajouter d'autres • Clic sans Shift pour coller)\n"
fi

# Lister les émojis de la catégorie
if [[ -f "$CAT_FILE" ]]; then
    cat "$CAT_FILE"
else
    echo "❌ Catégorie introuvable: $CATEGORY"
fi
