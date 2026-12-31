#!/usr/bin/env bash
# rofiDots installer — fonctionne en local (./install.sh) ou via curl :
#   curl -fsSL https://raw.githubusercontent.com/CheikhNaro/rofiDots/main/install.sh | bash
#
# Variables d'environnement optionnelles :
#   SKIP_DEPS=1    ne pas installer les dépendances système (paquets)
#   SKIP_SYSTEM=1  ne pas compiler/installer le plugin rofi-blocks dans /usr
set -euo pipefail

REPO_URL="https://github.com/CheikhNaro/rofiDots"
REPO_BRANCH="main"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
DEST="$CONFIG_HOME/rofi"
FONT_DEST="$DATA_HOME/fonts/rofiDots"
STAMP="$(date +%Y%m%d-%H%M%S)"

WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/rofiDots-install.XXXXXX")"
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

log()  { printf '[rofiDots] %s\n' "$*"; }
warn() { printf '[rofiDots] AVERTISSEMENT: %s\n' "$*" >&2; }

run_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        return 1
    fi
}

# Sauvegarde un fichier/dossier en évitant d'écraser un backup existant.
backup_path() {
    local target="$1"
    if [ ! -e "$target" ] && [ ! -L "$target" ]; then
        return 0
    fi
    local base="${target}.bak.${STAMP}"
    local backup="$base"
    local n=1
    while [ -e "$backup" ] || [ -L "$backup" ]; do
        backup="${base}.${n}"
        n=$((n + 1))
    done
    mv -- "$target" "$backup"
    log "Sauvegarde de $target vers $backup"
}

# ---------------------------------------------------------------------------
# 1. Source du dépôt (local ou téléchargement en mode curl | bash)
# ---------------------------------------------------------------------------
SOURCE_DIR=""
script_path="${BASH_SOURCE[0]:-}"
if [ -n "$script_path" ] && [ -f "$script_path" ]; then
    script_dir="$(cd "$(dirname "$script_path")" && pwd)"
    if [ -d "$script_dir/rofi" ] && [ -d "$script_dir/local-bin" ]; then
        SOURCE_DIR="$script_dir"
    fi
fi

if [ -z "$SOURCE_DIR" ]; then
    log "Mode curl détecté : téléchargement du dépôt $REPO_URL ($REPO_BRANCH)..."
    if ! command -v curl >/dev/null 2>&1; then
        echo "[rofiDots] Erreur : curl est requis pour l'installation en mode piped." >&2
        exit 1
    fi
    if ! command -v tar >/dev/null 2>&1; then
        echo "[rofiDots] Erreur : tar est requis pour l'installation en mode piped." >&2
        exit 1
    fi
    tarball="$WORK_DIR/rofiDots.tar.gz"
    curl -fsSL --retry 3 "$REPO_URL/archive/refs/heads/$REPO_BRANCH.tar.gz" -o "$tarball" || {
        echo "[rofiDots] Erreur : impossible de télécharger $REPO_URL." >&2
        exit 1
    }
    tar -xzf "$tarball" -C "$WORK_DIR"
    SOURCE_DIR="$WORK_DIR/rofiDots-$REPO_BRANCH"
    if [ ! -d "$SOURCE_DIR/rofi" ]; then
        echo "[rofiDots] Erreur : archive du dépôt invalide." >&2
        exit 1
    fi
fi

# ---------------------------------------------------------------------------
# 2. Détection de la distribution et installation des dépendances
# ---------------------------------------------------------------------------
detect_pkg_manager() {
    local id="" like=""
    if [ -r /etc/os-release ]; then
        id="$(set +u; . /etc/os-release 2>/dev/null; printf '%s' "${ID:-}")"
        like="$(set +u; . /etc/os-release 2>/dev/null; printf '%s' "${ID_LIKE:-}")"
    fi
    case " $id $like " in
        *" void "*) echo xbps ;;
        *" debian "*|*" ubuntu "*|*" linuxmint "*|*" pop "*|*" elementary "*) echo apt ;;
        *" fedora "*|*" rhel "*|*" centos "*|*" rocky "*|*" almalinux "*) echo dnf ;;
        *" arch "*|*" manjaro "*|*" endeavouros "*|*" cachyos "*|*" garuda "*|*" artix "*) echo pacman ;;
        *) echo "" ;;
    esac
}

fill_rofi_packages() {
    local pm="$1"
    PKGS_CORE=()
    PKGS_OPTIONAL=()
    case "$pm" in
        xbps)
            PKGS_CORE=(
                rofi rofi-devel qalculate wl-clipboard cliphist pango wtype jq
                ImageMagick curl libnotify glib util-linux procps-ng elogind
                xdg-utils xclip python3 fontconfig
                gcc make meson ninja pkgconf glib-devel json-glib-devel cairo-devel
            )
            PKGS_OPTIONAL=(
                NetworkManager bluez wireplumber pipewire brightnessctl wlsunset
                upower power-profiles-daemon powertop playerctl mpv mpv-mpris
                khal vdirsyncer grim slurp tesseract-ocr tesseract-ocr-fra
                tesseract-ocr-eng qrencode zbar swayidle SwayNotificationCenter
                SwayOSD quickshell btop kitty flatpak translate-shell awww matugen
                satty gpu-screen-recorder
            )
            ;;
        apt)
            PKGS_CORE=(
                rofi rofi-dev qalc wl-clipboard cliphist pango1.0-tools wtype jq
                imagemagick curl libnotify-bin libglib2.0-bin util-linux procps
                systemd xdg-utils xclip python3 fontconfig
                build-essential pkg-config meson ninja-build libglib2.0-dev
                libjson-glib-dev libcairo2-dev
            )
            PKGS_OPTIONAL=(
                network-manager bluez wireplumber pipewire pipewire-pulse pipewire-bin
                brightnessctl wlsunset upower power-profiles-daemon powertop playerctl
                mpv mpv-mpris khal vdirsyncer grim slurp tesseract-ocr
                tesseract-ocr-fra tesseract-ocr-eng qrencode zbar-tools swayidle
                sway-notification-center btop kitty flatpak translate-shell
            )
            ;;
        dnf)
            PKGS_CORE=(
                rofi rofi-devel qalculate wl-clipboard cliphist pango wtype jq
                ImageMagick curl libnotify glib2 util-linux procps-ng systemd
                xdg-utils xclip python3 fontconfig
                gcc make pkgconf-pkg-config meson ninja-build glib2-devel
                json-glib-devel cairo-devel
            )
            PKGS_OPTIONAL=(
                NetworkManager bluez wireplumber pipewire pipewire-pulseaudio
                pipewire-utils brightnessctl wlsunset upower power-profiles-daemon
                powertop playerctl mpv mpv-mpris khal vdirsyncer grim slurp tesseract
                tesseract-langpack-fra qrencode zbar swayidle SwayNotificationCenter
                quickshell btop kitty flatpak translate-shell
            )
            ;;
        pacman)
            PKGS_CORE=(
                rofi libqalculate wl-clipboard cliphist pango wtype jq imagemagick
                curl libnotify glib2 util-linux procps-ng systemd xdg-utils xclip
                python fontconfig
                gcc make pkgconf meson ninja cairo json-glib
            )
            PKGS_OPTIONAL=(
                networkmanager bluez wireplumber pipewire pipewire-pulse
                brightnessctl wlsunset upower power-profiles-daemon powertop
                playerctl mpv mpv-mpris khal vdirsyncer grim slurp tesseract
                tesseract-data-fra tesseract-data-eng qrencode zbar swayidle
                swaync btop kitty flatpak translate-shell satty quickshell awww
                matugen swayosd gpu-screen-recorder
            )
            ;;
    esac
}

pkg_available() {
    local pm="$1" p="$2"
    case "$pm" in
        apt) apt-cache show "$p" >/dev/null 2>&1 ;;
        dnf) dnf -q info "$p" >/dev/null 2>&1 ;;
        pacman) pacman -Si "$p" >/dev/null 2>&1 || pacman -Qi "$p" >/dev/null 2>&1 ;;
        xbps) xbps-query -R --property=pkgver "$p" >/dev/null 2>&1 || \
              xbps-query --property=pkgver "$p" >/dev/null 2>&1 ;;
        *) return 1 ;;
    esac
}

prepare_pkg_manager() {
    local pm="$1"
    case "$pm" in
        apt)
            command -v apt-get >/dev/null 2>&1 || { warn "apt-get introuvable ; dépendances ignorées."; return 1; }
            run_root apt-get update -qq || warn "apt-get update a échoué, tentative avec le cache existant."
            ;;
        dnf)
            command -v dnf >/dev/null 2>&1 || { warn "dnf introuvable ; dépendances ignorées."; return 1; }
            run_root dnf -q -y makecache || warn "dnf makecache a échoué."
            ;;
        pacman)
            command -v pacman >/dev/null 2>&1 || { warn "pacman introuvable ; dépendances ignorées."; return 1; }
            run_root pacman -Sy --noconfirm || warn "pacman -Sy a échoué, tentative avec la base existante."
            ;;
        xbps)
            command -v xbps-install >/dev/null 2>&1 || { warn "xbps-install introuvable ; dépendances ignorées."; return 1; }
            run_root xbps-install -Sy || warn "xbps-install -Sy a échoué, tentative avec les index existants."
            ;;
        *) return 1 ;;
    esac
}

MISSING_PKGS=()

install_pkg_group() {
    local pm="$1" label="$2" list_name="$3"
    local -n list="$list_name"
    local avail=() missing=() p failed=()
    [ "${#list[@]}" -gt 0 ] || return 0

    for p in "${list[@]}"; do
        if pkg_available "$pm" "$p"; then
            avail+=("$p")
        else
            missing+=("$p")
            MISSING_PKGS+=("$p")
        fi
    done
    [ "${#avail[@]}" -gt 0 ] || return 0

    log "Installation des paquets ($label, $pm) : ${avail[*]}"
    if ! run_root "${INSTALL_CMD[@]}" "${avail[@]}"; then
        warn "Installation groupée ($label) échouée ; nouvelle tentative paquet par paquet..."
        for p in "${avail[@]}"; do
            run_root "${INSTALL_CMD[@]}" "$p" >/dev/null 2>&1 || failed+=("$p")
        done
        if [ "${#failed[@]}" -gt 0 ]; then
            warn "Paquets non installés ($label) : ${failed[*]}"
        fi
    fi
}

install_rofi_deps() {
    local pm="$1"
    fill_rofi_packages "$pm"
    if [ "${#PKGS_CORE[@]}" -eq 0 ] && [ "${#PKGS_OPTIONAL[@]}" -eq 0 ]; then
        return 0
    fi
    if ! run_root true; then
        warn "sudo est requis pour installer les paquets ; dépendances ignorées."
        return 0
    fi
    if ! prepare_pkg_manager "$pm"; then
        return 0
    fi

    INSTALL_CMD=()
    case "$pm" in
        apt) INSTALL_CMD=(env DEBIAN_FRONTEND=noninteractive apt-get install -y) ;;
        dnf) INSTALL_CMD=(dnf -y install) ;;
        pacman) INSTALL_CMD=(pacman -S --needed --noconfirm) ;;
        xbps) INSTALL_CMD=(xbps-install -y) ;;
    esac

    MISSING_PKGS=()
    install_pkg_group "$pm" "essentiels" PKGS_CORE
    install_pkg_group "$pm" "applets optionnels" PKGS_OPTIONAL

    if [ "${#MISSING_PKGS[@]}" -gt 0 ]; then
        log "Paquets non disponibles dans les dépôts de cette distribution (ignorés) : ${MISSING_PKGS[*]}"
        log "Installez-les depuis les sources/Flatpak si vous utilisez les fonctions correspondantes (voir README.md)."
    fi
}

if [ "${SKIP_DEPS:-0}" = "1" ]; then
    log "Installation des dépendances ignorée (SKIP_DEPS=1)."
else
    PKG_MANAGER="$(detect_pkg_manager)"
    if [ -z "$PKG_MANAGER" ]; then
        warn "Distribution non reconnue via /etc/os-release : dépendances non installées (voir README.md)."
    else
        log "Distribution détectée : gestionnaire de paquets $PKG_MANAGER"
        install_rofi_deps "$PKG_MANAGER"
    fi
fi

# ---------------------------------------------------------------------------
# 3. rofi-blocks (plugin rofi pour la calculatrice) — compilé depuis les sources
# ---------------------------------------------------------------------------
ROFI_BLOCKS_STATUS="non installé"

build_rofi_blocks() {
    local src="$SOURCE_DIR/rofi-blocks"
    if [ ! -d "$src" ]; then
        warn "Source rofi-blocks introuvable dans le dépôt ; plugin ignoré."
        return 0
    fi
    if [ "${SKIP_SYSTEM:-0}" = "1" ]; then
        log "SKIP_SYSTEM=1 : compilation/installation de rofi-blocks ignorée."
        return 0
    fi
    local missing=() c
    for c in meson ninja pkg-config; do
        command -v "$c" >/dev/null 2>&1 || missing+=("$c")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        warn "outils manquants (${missing[*]}) pour compiler rofi-blocks ; plugin ignoré."
        return 0
    fi
    if ! pkg-config --exists rofi; then
        warn "fichiers de développement rofi introuvables (pkg-config rofi) ; plugin rofi-blocks ignoré."
        return 0
    fi

    local build_dir="$WORK_DIR/rofi-blocks-build"
    log "Compilation de rofi-blocks..."
    if ! meson setup "$build_dir" "$src" --buildtype=release -Dui_test=false \
            >"$WORK_DIR/rofi-blocks-meson.log" 2>&1; then
        warn "échec de la configuration de rofi-blocks :"
        tail -n 20 "$WORK_DIR/rofi-blocks-meson.log" >&2 || true
        return 0
    fi
    if ! ninja -C "$build_dir" >"$WORK_DIR/rofi-blocks-ninja.log" 2>&1; then
        warn "échec de la compilation de rofi-blocks :"
        tail -n 20 "$WORK_DIR/rofi-blocks-ninja.log" >&2 || true
        return 0
    fi

    local so plugin_dir
    so="$(find "$build_dir" -name 'blocks.so' -type f -print -quit)"
    if [ -z "$so" ]; then
        warn "blocks.so introuvable après compilation ; plugin ignoré."
        return 0
    fi

    plugin_dir="$(pkg-config --variable=pluginsdir rofi 2>/dev/null || true)"
    [ -n "$plugin_dir" ] || plugin_dir="/usr/lib/rofi"

    if ! run_root true; then
        warn "sudo est requis pour installer $plugin_dir/blocks.so ; plugin non installé."
        return 0
    fi
    if ! run_root install -Dm755 "$so" "$plugin_dir/blocks.so"; then
        warn "impossible d'installer $plugin_dir/blocks.so."
        return 0
    fi
    ROFI_BLOCKS_STATUS="installé ($plugin_dir/blocks.so)"
    log "rofi-blocks installé dans $plugin_dir/blocks.so"
}

build_rofi_blocks

# ---------------------------------------------------------------------------
# 4. Configuration rofi (avec sauvegarde et préservation colors.rasi/settings.conf)
# ---------------------------------------------------------------------------
mkdir -p "$CONFIG_HOME"

saved_colors=""
if [ -e "$DEST/colors.rasi" ]; then
    saved_colors="$WORK_DIR/colors.rasi"
    cp -a "$DEST/colors.rasi" "$saved_colors"
fi

saved_settings=""
if [ -e "$DEST/settings.conf" ]; then
    saved_settings="$WORK_DIR/settings.conf"
    cp -a "$DEST/settings.conf" "$saved_settings"
fi

backup_path "$DEST"

cp -a "$SOURCE_DIR/rofi" "$DEST"
find "$DEST/scripts" -type f \( -name '*.sh' -o -name '*.py' \) -exec chmod +x {} + 2>/dev/null || true

# Polices fournies (JetBrainsMono Nerd Font, Noto Color Emoji, Ubuntu, Anton,
# IcoMoon Feather, The Last Shuriken)
if [ -d "$SOURCE_DIR/rofi/fonts" ]; then
    backup_path "$FONT_DEST"
    mkdir -p "$FONT_DEST"
    cp -a "$SOURCE_DIR/rofi/fonts/." "$FONT_DEST/"
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f "$FONT_DEST" >/dev/null 2>&1 || true
    fi
    log "Polices installées dans $FONT_DEST"
fi

# Avatars (~/.faces)
faces_dest="$HOME/.faces"
if [ -d "$SOURCE_DIR/faces" ]; then
    backup_path "$faces_dest"
    cp -a "$SOURCE_DIR/faces" "$faces_dest"
    log "Avatars installés dans $faces_dest"
fi

# Helpers/binaires locaux (~/.local/bin : iris, prism-lock, quickpaper)
if [ -d "$SOURCE_DIR/local-bin" ]; then
    mkdir -p "$HOME/.local/bin"
    while IFS= read -r -d '' f; do
        name="$(basename "$f")"
        backup_path "$HOME/.local/bin/$name"
        cp -a "$f" "$HOME/.local/bin/$name"
        chmod +x "$HOME/.local/bin/$name"
    done < <(find "$SOURCE_DIR/local-bin" -mindepth 1 -maxdepth 1 -type f -print0)
    log "Helpers locaux installés dans $HOME/.local/bin (iris, prism-lock, quickpaper)"
fi

if [ -n "$saved_colors" ]; then
    cp -a "$saved_colors" "$DEST/colors.rasi"
    log "colors.rasi existant préservé : $DEST/colors.rasi"
fi

if [ -n "$saved_settings" ]; then
    cp -a "$saved_settings" "$DEST/settings.conf"
    log "settings.conf existant préservé : $DEST/settings.conf"
fi

# ---------------------------------------------------------------------------
# 5. Récapitulatif
# ---------------------------------------------------------------------------
echo
echo "rofiDots installé dans $DEST"
echo "Plugin rofi-blocks : $ROFI_BLOCKS_STATUS"
echo
echo "Commandes principales :"
echo "  Launcher rofi        : bash $DEST/scripts/launcher.sh"
echo "  Control center rofi  : bash $DEST/scripts/control-center.sh"
echo
echo "Autres scripts rofi :"
echo "  Power menu           : bash $DEST/scripts/powermenu.sh"
echo "  Emoji picker         : bash $DEST/scripts/emoji.sh"
echo "  Calculatrice         : bash $DEST/scripts/calculator.sh"
echo "  Presse-papiers       : bash $DEST/scripts/clipboard.sh"
echo "  Capture d'écran      : bash $DEST/scripts/screenshot.sh"
echo "  Wallpapers           : bash $DEST/scripts/rofipaper.sh"
echo
echo "Fournis par l'installation (pas besoin de les installer) :"
echo "  - iris, prism-lock, quickpaper dans ~/.local/bin"
echo "  - polices dans $FONT_DEST"
echo
echo "Outils externes optionnels à installer manuellement si absents :"
echo "  - wayfreeze (gel de l'écran pendant la sélection de capture) : https://github.com/Jappie3/wayfreeze"
echo "  - gpu-screen-recorder (enregistrement d'écran) : https://flathub.org/fr/apps/com.dec05eba.gpu_screen_recorder"
echo "  - quickshell (qs) : sélecteur de fenêtres et overlay d'enregistrement : https://github.com/quickshell-mirror/quickshell"
echo "  - awww (fond d'écran) : https://codeberg.org/LGFae/awww"
echo "  - matugen (couleurs générées depuis le fond) : https://github.com/InioX/matugen"
echo "  - SwayOSD (swayosd-client) : https://github.com/ErikReider/SwayOSD"
echo "  - satty / swappy / flameshot (éditeur de capture, ROFI_SCREENSHOT_EDITOR)"
echo "  - Linksy (Flatpak mg.diary.linksy.Linksy) : bouton Phone Connect"
echo "  - umbriel (IPC alternatif si vous n'utilisez pas MangoWM) : https://github.com/noctalia-dev/umbriel"
echo "  - MangoWM patché : https://github.com/CheikhNaro/mangoWM"
echo "  - mangoDots (config MangoWM, quickScreenShot, quickPaper, quickSoundWave, icônes) : https://github.com/CheikhNaro/mangoDots"
echo "  - Voir README.md pour les liens et les détails."
if [[ ":$PATH:" != *":$HOME/.local/bin:"* ]]; then
    echo
    echo "Note : ajoutez ~/.local/bin à votre PATH pour utiliser iris, prism-lock et quickpaper."
fi
