#!/bin/bash
# ── rofi-side-image.sh ──────────────────────────────────────────────────
# Génère les images de fond rofi à partir du wallpaper actuel de Noctalia :
#   - assets/side.jpg      → panneau preview du launcher (modules/mainbox.rasi)
#   - assets/powermenu.jpg → bandeau du powermenu (powermenu/type-5/style-1.rasi)
#
# Appelé par rofi-dropdown.sh et powermenu.sh avant chaque lancement.
# Le résultat est mis en cache : régénération uniquement si le wallpaper change.
#
# Usage manuel :  bash ~/.config/rofi/scripts/rofi-side-image.sh --force
# ────────────────────────────────────────────────────────────────────────
set -u

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/rofi-side-image.lock"
flock 9

STAMP="$HOME/.config/rofi/assets/.side.src"
SETTINGS="$HOME/.local/state/noctalia/settings.toml"
CAROUSEL="$HOME/.local/state/noctalia/plugins/data/yngwe/wallpaperCarousel/host-state.json"

# Cibles : fichier:largeur:hauteur:assombrissement (en %, 0 = aucune, 100 = noir)
TARGETS=(
    "$HOME/.config/rofi/assets/side.jpg:346:470:20"
    "$HOME/.config/rofi/assets/powermenu.jpg:800:238:40"
)

# Zone de l'image conservée lors du recadrage (center, east, west, north…)
GRAVITY=center

# ── 1. Retrouver le wallpaper courant ───────────────────────────────────
# Si un chemin d'image valide est passé en argument (ex: hook Noctalia),
# on l'utilise directement ; sinon fallback sur settings.toml.
FORCE=0
ARG_SRC=""
for arg in "$@"; do
    case "$arg" in
        --force) FORCE=1 ;;
        *) [ -z "$ARG_SRC" ] && [ -f "$arg" ] && ARG_SRC="$arg" ;;
    esac
done

if [ -n "$ARG_SRC" ]; then
    SRC="$ARG_SRC"
else
SRC=$(python3 - "$SETTINGS" "$CAROUSEL" <<'PY' 2>/dev/null
import json, os, sys

settings, carousel = sys.argv[1], sys.argv[2]
path = ""

try:
    import tomllib
    with open(settings, "rb") as fh:
        w = tomllib.load(fh).get("wallpaper", {}) or {}
    monitors = w.get("monitors", {}) or {}
    order = ["eDP-1"] + [k for k in monitors if k != "eDP-1"]
    for k in order:
        p = (monitors.get(k) or {}).get("path") or ""
        if p and os.path.isfile(p):
            path = p
            break
    if not path:
        for k in ("default", "last"):
            p = (w.get(k) or {}).get("path") or ""
            if p and os.path.isfile(p):
                path = p
                break
except Exception:
    pass

if not path:
    try:
        d = json.load(open(carousel))
        for v in (d.get("currentWallpaper") or {}).values():
            if v and os.path.isfile(v):
                path = v
                break
    except Exception:
        pass

print(path)
PY
)
fi

if [ -z "$SRC" ] || [ ! -f "$SRC" ]; then
    # Rien de détecté : on garde les images existantes.
    exit 0
fi

# ── 2. Cache : ne rien faire si le wallpaper n'a pas changé ─────────────
SIG="$SRC|$(stat -c '%Y' "$SRC" 2>/dev/null)"
if [ "$FORCE" != 1 ] && [ "$(cat "$STAMP" 2>/dev/null)" = "$SIG" ]; then
    all_present=1
    for t in "${TARGETS[@]}"; do
        IFS=: read -r out _ <<< "$t"
        [ -f "$out" ] || all_present=0
    done
    [ "$all_present" = 1 ] && exit 0
fi

# ── 3. Recadrage "cover" en un seul décodage de l'image source ─────────
CONVERT_CMD=convert
command -v magick >/dev/null 2>&1 && CONVERT_CMD=magick

mkdir -p "$HOME/.config/rofi/assets"
all_ok=1
ARGS=()
TMPS=()
OUTS=()
last_idx=$(( ${#TARGETS[@]} - 1 ))

for i in "${!TARGETS[@]}"; do
    IFS=: read -r OUT W H DARK <<< "${TARGETS[$i]}"
    TMP=$(mktemp "${TMPDIR:-/tmp}/rofi-bg.XXXXXX.jpg")
    TMPS+=("$TMP")
    OUTS+=("$OUT")
    if [ "$i" -lt "$last_idx" ]; then
        ARGS+=( "(" "+clone" -thumbnail "${W}x${H}^" -gravity "$GRAVITY" -extent "${W}x${H}"
                -fill black -colorize "${DARK}%" -quality 90 -write "$TMP" "+delete" ")" )
    else
        ARGS+=( -thumbnail "${W}x${H}^" -gravity "$GRAVITY" -extent "${W}x${H}"
                -fill black -colorize "${DARK}%" -quality 90 "$TMP" )
    fi
done

if "$CONVERT_CMD" -limit thread 1 -define jpeg:size=800x470 "$SRC" "${ARGS[@]}" 2>/dev/null; then
    for i in "${!TMPS[@]}"; do
        if [ -s "${TMPS[$i]}" ]; then
            mv -f "${TMPS[$i]}" "${OUTS[$i]}"
        else
            rm -f "${TMPS[$i]}"
            all_ok=0
        fi
    done
else
    rm -f "${TMPS[@]}"
    all_ok=0
fi

[ "$all_ok" = 1 ] && printf '%s' "$SIG" > "$STAMP"
