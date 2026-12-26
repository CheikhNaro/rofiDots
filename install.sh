#!/usr/bin/env bash
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dest="${XDG_CONFIG_HOME:-$HOME/.config}/rofi"

mkdir -p "$(dirname "$dest")"

saved_colors=""
if [ -e "$dest/colors.rasi" ]; then
    saved_colors="$(mktemp)"
    cp "$dest/colors.rasi" "$saved_colors"
fi

saved_settings=""
if [ -e "$dest/settings.conf" ]; then
    saved_settings="$(mktemp)"
    cp "$dest/settings.conf" "$saved_settings"
fi

if [ -e "$dest" ]; then
    backup="${dest}.bak.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up existing config to $backup"
    mv "$dest" "$backup"
fi

cp -a "$here/rofi" "$dest"
chmod +x "$dest/scripts/"*.sh "$dest/scripts/"*.py 2>/dev/null || true
chmod +x "$dest/scripts/walls/"*.sh 2>/dev/null || true

# Install bundled fonts (Nerd Font, Noto Color Emoji, Ubuntu, Anton, Feather, Last Shuriken)
font_dest="${XDG_DATA_HOME:-$HOME/.local/share}/fonts/rofiDots"
if [ -d "$here/rofi/fonts" ]; then
    mkdir -p "$font_dest"
    cp -a "$here/rofi/fonts/." "$font_dest/"
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$font_dest" >/dev/null 2>&1 || true
    echo "Installed fonts to $font_dest"
fi

# Install bundled avatar images (~/.faces)
faces_dest="$HOME/.faces"
if [ -d "$here/faces" ]; then
    if [ -e "$faces_dest" ]; then
        backup="${faces_dest}.bak.$(date +%Y%m%d-%H%M%S)"
        echo "Backing up existing $faces_dest to $backup"
        mv "$faces_dest" "$backup"
    fi
    cp -a "$here/faces" "$faces_dest"
    echo "Installed avatar images to $faces_dest"
fi

# Install bundled local helpers/binaries (~/.local/bin: iris, prism-lock, quickpaper)
if [ -d "$here/local-bin" ]; then
    mkdir -p "$HOME/.local/bin"
    cp -a "$here/local-bin/." "$HOME/.local/bin/"
    find "$HOME/.local/bin" -maxdepth 1 -type f -exec chmod +x {} +
    echo "Installed local helpers (iris, prism-lock, quickpaper) to $HOME/.local/bin"
fi

if [ -n "$saved_colors" ]; then
    cp "$saved_colors" "$dest/colors.rasi"
    rm -f "$saved_colors"
    echo "Preserved existing $dest/colors.rasi"
fi

if [ -n "$saved_settings" ]; then
    cp "$saved_settings" "$dest/settings.conf"
    rm -f "$saved_settings"
    echo "Preserved existing $dest/settings.conf"
fi

echo "Installed rofiDots to $dest"
echo "Scripts:"
echo "  rofiLauncher:     bash $dest/scripts/launcher.sh"
echo "  rofiControlCenter: bash $dest/scripts/control-center.sh"
echo "  rofiPowerMenu:    bash $dest/scripts/powermenu.sh"
echo "  rofiEmojiPicker:  bash $dest/scripts/emoji.sh"
echo "  rofiCalculator:   bash $dest/scripts/calculator.sh"
echo "  rofiWallpaper:    bash $dest/scripts/rofipaper.sh"
