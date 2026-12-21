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

if [ -e "$dest" ]; then
    backup="${dest}.bak.$(date +%Y%m%d-%H%M%S)"
    echo "Backing up existing config to $backup"
    mv "$dest" "$backup"
fi

cp -a "$here/rofi" "$dest"
chmod +x "$dest/scripts/"*.sh "$dest/scripts/"*.py 2>/dev/null || true
chmod +x "$dest/scripts/walls/"*.sh 2>/dev/null || true

if [ -n "$saved_colors" ]; then
    cp "$saved_colors" "$dest/colors.rasi"
    rm -f "$saved_colors"
    echo "Preserved existing $dest/colors.rasi"
fi

echo "Installed rofiDots to $dest"
echo "Scripts:"
echo "  rofiLauncher:   bash $dest/scripts/rofi-launcher.sh"
echo "  rofiPowerMenu:  bash $dest/scripts/rofi-powermenu.sh"
echo "  rofiMojiPicker: bash $dest/scripts/rofi-emoji.sh"
