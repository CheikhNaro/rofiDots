# rofiDots

Modular **Rofi (Wayland)** configuration suite featuring a themed app/file launcher, a power menu, and a wide-grid emoji picker — all synchronized with [Noctalia](https://github.com/noctalia-dev/noctalia-shell) colors and designed for [mangoWM](https://github.com/CheikhNaro/mangoWM) (works on any wlroots compositor).


https://github.com/user-attachments/assets/24dcaca9-896e-4303-9167-01a6c64fc868

---

## Components

### 1. `rofiLauncher`
An application and file-browser launcher (`drun` + `filebrowser` modes) with a side-image layout and live theme synchronization.
- **Entry script:** [`rofi/scripts/rofi-launcher.sh`](rofi/scripts/rofi-launcher.sh)
- **Theme files:** [`rofi/config.rasi`](rofi/config.rasi) + [`rofi/modules/`](rofi/modules/) (`window.rasi`, `mainbox.rasi`, `inputbar.rasi`, `preview.rasi`, `mode-switcher.rasi`, `listview.rasi`, `element.rasi`, `message.rasi`)
- **Features:**
  - Single-keybind toggle (running it while open closes Rofi)
  - Fuzzy matching with built-in `fzf` sorting (`drun` + `filebrowser`)
  - Side banner (`rofi/assets/side.jpg`) automatically updated from the active wallpaper via [`rofi/scripts/rofi-side-image.sh`](rofi/scripts/rofi-side-image.sh)
  - Dynamic `go-up` SVG icon tinted with the active Noctalia accent color and automatic GTK icon theme inheritance (`rofi-transparent`)
  - **Transparency & Blur Toggle:** [`rofi/scripts/rofi-style-toggle.sh`](rofi/scripts/rofi-style-toggle.sh) switches between semi-transparent blurred background (`on`) and opaque background (`off`) via `$HOME/.cache/rofi-style`

### 2. `rofiPowerMenu`
A compact, keyboard-and-mouse power menu with system status info and wallpaper-matched background.
- **Entry script:** [`rofi/scripts/rofi-powermenu.sh`](rofi/scripts/rofi-powermenu.sh)
- **Theme file:** [`rofi/modules/powermenu.rasi`](rofi/modules/powermenu.rasi)
- **Actions & Single-Key Shortcuts:**
  - `l` — Lock (`loginctl lock-session`)
  - `s` — Suspend (`loginctl lock-session && systemctl suspend`)
  - `d` — Logout (`loginctl terminate-user "$USER"`)
  - `h` — Hibernate (`systemctl hibernate`)
  - `r` — Reboot (`systemctl reboot`)
  - `p` — Shutdown (`systemctl poweroff`)
- **Features:**
  - Displays `$USER@$host`, last login timestamp, and system uptime
  - Uses `rofi/assets/powermenu.jpg` as header/background artwork
  - Toggle-friendly on repeated keybind press

### 3. `rofiMojiPicker`
A wide-grid emoji picker with 9 category tabs, bilingual EN/FR search, multi-select accumulation, and auto-paste support.
- **Entry script:** [`rofi/scripts/rofi-emoji.sh`](rofi/scripts/rofi-emoji.sh)
- **Helper scripts:** [`rofi/scripts/emoji-category.sh`](rofi/scripts/emoji-category.sh), [`rofi/scripts/emoji-rebuild-categories.py`](rofi/scripts/emoji-rebuild-categories.py)
- **Theme & Data:** [`rofi/modules/emoji.rasi`](rofi/modules/emoji.rasi), [`rofi/assets/emoji-categories/`](rofi/assets/emoji-categories/)
- **Features:**
  - 9 category tabs (`people`, `animals`, `nature`, `food`, `activity`, `travel`, `objects`, `symbols`, `flags`) with Nerd Font icons
  - Bilingual English & French CLDR keyword matching (including unaccented variants)
  - Click / `Enter` to copy via `wl-copy` (or `xclip` fallback) and automatically refocus & paste (`Ctrl+V` via `wtype`) into the previously active window on MangoWM / Umbriel
  - `Shift+Click` or right-click to accumulate multiple emojis before pasting

---

## Dependencies

| Package | Needed for | Fedora | Arch |
|---|---|---|---|
| `rofi` (≥ 1.7, Wayland) | Launcher, Power Menu, Emoji Picker | `sudo dnf install rofi` | `sudo pacman -S rofi` |
| `wl-clipboard` | Copying emojis (`wl-copy`) | `sudo dnf install wl-clipboard` | `sudo pacman -S wl-clipboard` |
| `jq` | Window focus detection for auto-paste | `sudo dnf install jq` | `sudo pacman -S jq` |
| `wtype` | Auto-paste `Ctrl+V` on Wayland | `sudo dnf install wtype` | `sudo pacman -S wtype` |
| `imagemagick` (`magick`) | Regenerating `side.jpg` & `powermenu.jpg` | `sudo dnf install ImageMagick` | `sudo pacman -S imagemagick` |
| `noto-color-emoji` | Color emoji rendering | `sudo dnf install google-noto-color-emoji-fonts` | `sudo pacman -S noto-fonts-emoji` |
| Nerd Font (`JetBrainsMono Nerd Font`) | UI & category tab icons | `sudo dnf install nerd-fonts-jetbrains-mono` | `sudo pacman -S ttf-jetbrains-mono-nerd` |

---

## Installation

### Automated Install

```bash
git clone https://github.com/CheikhNaro/rofiDots.git
cd rofiDots
chmod +x install.sh
./install.sh
```

The installer backs up any existing `$HOME/.config/rofi` directory (to `$HOME/.config/rofi.bak.<timestamp>`), preserves any existing `colors.rasi` if present, copies the configuration to `$HOME/.config/rofi`, and marks all scripts executable.

### Manual Install

```bash
mkdir -p "$HOME/.config"
cp -a rofi "$HOME/.config/rofi"
chmod +x "$HOME/.config/rofi/scripts/"*.sh "$HOME/.config/rofi/scripts/"*.py
```

---

## Keybindings (MangoWM Example)

```ini
# rofiLauncher
bindn=SUPER,space,spawn,bash $HOME/.config/rofi/scripts/rofi-launcher.sh
bindn=SUPER+ALT,space,spawn,bash $HOME/.config/rofi/scripts/rofi-style-toggle.sh

# rofiPowerMenu
bindn=SUPER,L,spawn,bash $HOME/.config/rofi/scripts/rofi-powermenu.sh

# rofiMojiPicker
bindn=SUPER,period,spawn,bash $HOME/.config/rofi/scripts/rofi-emoji.sh
```
