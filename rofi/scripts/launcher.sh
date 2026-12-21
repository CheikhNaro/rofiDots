#!/bin/bash
# ── 1. Toggle : ferme rofi s'il est déjà ouvert ────────────────
if pgrep -x rofi > /dev/null; then
    pkill -x rofi
    exit 0
fi

# ── 2. Icône "go-up" (dossier parent) aux couleurs du thème courant ────
GO_UP_DIR="$HOME/.local/share/icons/rofi-transparent/scalable/actions"
ACCENT=$(sed -n 's/.*accent:[[:space:]]*#\([0-9a-fA-F]\{6\}\).*/\1/p' \
    "$HOME/.config/rofi/colors.rasi" 2>/dev/null | tr 'a-f' 'A-F')
if [ -n "$ACCENT" ]; then
    SVG=$(cat <<EOF
<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
  <!-- Dossier parent — régénéré par rofi-launcher.sh, accent=$ACCENT -->
  <path d="M6 16c0-3.3 2.7-6 6-6h13.5c2 0 3.9.9 5.2 2.4L33.5 16H52c3.3 0 6 2.7 6 6v24c0 3.3-2.7 6-6 6H12c-3.3 0-6-2.7-6-6V16z" fill="#$ACCENT" fill-opacity="0.22" stroke="#$ACCENT" stroke-width="3" stroke-linejoin="round"/>
  <path d="M24 36l8-8 8 8M32 28v18" fill="none" stroke="#$ACCENT" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
EOF
)
    if [ "$(cat "$GO_UP_DIR/go-up.svg" 2>/dev/null)" != "$SVG" ]; then
        mkdir -p "$GO_UP_DIR"
        printf '%s\n' "$SVG" > "$GO_UP_DIR/go-up.svg"
    fi
fi

# ── 3. Synchronisation du thème d'icônes GTK → rofi-transparent ─
CURRENT_THEME=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")
IDX="$HOME/.local/share/icons/rofi-transparent/index.theme"
if [ -n "$CURRENT_THEME" ] && [ -f "$IDX" ]; then
    if ! grep -qx "Inherits=$CURRENT_THEME" "$IDX"; then
        sed -i "s/^Inherits=.*/Inherits=$CURRENT_THEME/" "$IDX"
    fi
fi

# ── 4. Transparence + blur selon l'état ─────────────────────────
# L'état est basculé par rofi-style-toggle.sh (Super+Alt+Espace).
# OFF = alpha forcé à ff (opaque) → le blur de Mango n'est plus visible.
# ON  = on laisse colors.rasi tel quel (transparence + blur).
STATE_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/rofi-style"
COLORS="$HOME/.config/rofi/colors.rasi"
THEME_ARGS=()
PREVIEW_ARGS=()

set_alpha() {
    local c="${1#\#}" a="$2"
    if [ "${#c}" -eq 8 ]; then
        c="${c:0:6}"
    elif [ "${#c}" -ne 6 ]; then
        return 1
    fi
    printf '#%s%s' "$c" "$a"
}

if [ "$(cat "$STATE_FILE" 2>/dev/null || echo on)" = "off" ]; then
    BG=$(sed -n 's/^[[:space:]]*bg:[[:space:]]*\(#[0-9a-fA-F]\{6,8\}\);.*/\1/p' "$COLORS" 2>/dev/null | head -1)
    BGALT=$(sed -n 's/^[[:space:]]*bg-alt:[[:space:]]*\(#[0-9a-fA-F]\{6,8\}\);.*/\1/p' "$COLORS" 2>/dev/null | head -1)
    if [ -n "$BG" ] && [ -n "$BGALT" ]; then
        if OPAQUE_BG=$(set_alpha "$BG" ff) && OPAQUE_BGALT=$(set_alpha "$BGALT" ff); then
            THEME_ARGS=(-theme-str "* { bg: $OPAQUE_BG; bg-alt: $OPAQUE_BGALT; }")
        fi
    fi
fi

# ── 5. Lancement de rofi ────────────────────────────────────────
# Preview optionnel : ROFI_PREVIEW=off masque le panneau preview et
# compacte la fenêtre (utile pour comparer le ressenti du redimensionnement).
if [ "${ROFI_PREVIEW:-on}" = "off" ]; then
    PREVIEW_ARGS=(-theme-str 'listbox { enabled: false; } window { width: 320px; }')
fi

# (side.jpg est actualisé par side-image.sh après un changement de fond)
LC_COLLATE=fr_FR.UTF-8 rofi -show drun \
     -show-icons \
     -drun-use-desktop-cache \
     -drun-reload-desktop-cache \
     -me-select-entry '' \
     -me-accept-entry MousePrimary \
     -theme "$HOME/.config/rofi/config.rasi" \
     "${THEME_ARGS[@]}" \
     "${PREVIEW_ARGS[@]}" &
