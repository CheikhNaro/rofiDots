# rofiDots

Modular **Rofi (Wayland)** configuration suite: app launcher, control center with system applets, power menu, emoji picker, calculator and wallpaper browser (`rofipaper`). Colors are synchronized with [Noctalia](https://github.com/noctalia-dev/noctalia-shell) / Matugen and it is designed for [mangoWM](https://github.com/CheikhNaro/mangoWM) (most applets work on any wlroots compositor).

---

## Components

### 1. `rofiLauncher`
Application launcher (`drun`) with side preview panel, live icon tinting and transparency/blur toggle.
- **Entry script:** `rofi/scripts/launcher.sh`
- **Theme:** `rofi/config.rasi` + `rofi/modules/launcher/*.rasi`
- **Helpers:** `rofi/scripts/style-toggle.sh` (opaque/blur toggle), `rofi/scripts/side-image.sh` (builds `assets/side.jpg` and `assets/powermenu.jpg` from the active wallpaper)
- **Features:** toggle on repeated keypress, fuzzy matching/fzf sorting, GTK icon theme sync, dynamic `go-up` icon colored with the accent color.

### 2. `rofiControlCenter`
Grid wrapper that launches the following applets (theme: `rofi/modules/applets/control-center.rasi`):
- **Wi-Fi** — `scripts/wifi.sh` (`nmcli`)
- **Bluetooth** — `scripts/bluetooth.sh` (`bluetoothctl`)
- **Volume** — `scripts/volume.sh` (`wpctl`/`pactl`, `jq`)
- **Brightness / night light** — `scripts/brightness.sh` (`brightnessctl`, `wlsunset`)
- **Battery / power profile** — `scripts/battery.sh` (`upower`, `powerprofilesctl`, optional `powertop` + `kitty`)
- **Music** — `scripts/music.sh` (`playerctl`, `curl`)
- **Calendar** — `scripts/calendar.sh` (optional `khal` + `vdirsyncer`)
- **Pomodoro** — `scripts/pomodoro.sh` (`notify-send`, `paplay`/`pw-play`)
- **Calculator** — `scripts/calculator.sh` (`rofi-calc`, `wl-copy`)
- **Color picker** — `scripts/colorpicker.sh` (`iris`, external binary)
- **QR code** — `scripts/qrcode.sh` (`qrencode`, `zbarimg`, `grim`, `slurp`, `wl-clipboard`)
- **OCR** — `scripts/ocr.sh` (`tesseract`, `grim`, `slurp`, ImageMagick; optional `trans`)
- **Google Lens** — `scripts/google-lens.sh` (`grim`, `slurp`, `curl`, `jq`, `xdg-open`)
- **Screen recorder** — `scripts/screen-recorder.sh` (`gpu-screen-recorder`, `mmsg`/`jq`; Quickshell `quickScreenShot` optional)
- **Wallpapers** — `scripts/rofipaper.sh` + `scripts/walls/*` (`awww`, `matugen`, `curl`, `jq`, ImageMagick)
- **Caffeine** — `scripts/caffeine.sh` (`swayidle`)

External launchers used by some buttons are optional: `swaync-client` (DND/notifications), `swayosd-client` (OSD), `qs` (Quickshell screenshot), `flatpak` (Linksy), `btop`/`kitty` (system monitor), `mangomon_gui.py`.

### 3. `rofiPowerMenu`
Power menu using `loginctl` (`lock`, `suspend`, `terminate-user`, `reboot`, `poweroff`).
- **Entry script:** `rofi/scripts/powermenu.sh`
- **Theme:** `rofi/modules/applets/powermenu.rasi`
- **Shortcuts:** `L` lock, `S` suspend, `D` logout, `R` reboot, `P` shutdown.

### 4. `rofiEmojiPicker`
Wide-grid emoji picker with 9 category tabs, bilingual EN/FR search, multi-select and auto-paste.
- **Entry scripts:** `rofi/scripts/emoji.sh`, `rofi/scripts/emoji-category.sh`
- **Data / rebuild:** `rofi/assets/emoji-categories/`; regenerate with `python3 rofi/scripts/emoji-rebuild-categories.py` (requires `python3` and `/usr/share/noctalia/assets/emoji.json`)
- **Theme:** `rofi/modules/applets/emoji.rasi`
- **Auto-paste:** uses `mmsg` (mangoWM, optional) or `umbriel` + `jq` + `wtype`; falls back to copy only.

### 5. `rofiCalculator`
Launcher around the `rofi-calc` plugin with clipboard copy.
- **Script:** `rofi/scripts/calculator.sh`
- **Theme:** `rofi/modules/applets/calculator.rasi`

### 6. `rofiWallpaper` (`rofipaper`)
Wallpaper browser/applyer with local folder and Wallhaven (SFW, no API key) tabs.
- **Scripts:** `rofi/scripts/rofipaper.sh`, `rofi/scripts/walls/{rofipaper-helpers,rofipaper-local,rofipaper-wallhaven}.sh`
- **Theme:** `rofi/modules/applets/rofipaper.rasi`
- Default local folder: `~/Images/Wallpaper` (edit in `rofipaper-local.sh` / `rofipaper.sh`).

---

## Dependencies

> Priority: Void Linux first, then Debian/Ubuntu, Fedora and Arch.
> The configuration is **bash + rofi** based: core dependencies are enough for the launcher, power menu and emoji picker. Everything else is feature-specific.

### Core (launcher, power menu, emoji picker)

| Package / binary | Needed for | Void Linux (`xbps-install -S`) | Debian / Ubuntu (`apt install`) | Fedora (`dnf install`) | Arch (`pacman -S`) |
|---|---|---|---|---|---|
| `rofi` (Wayland capable) | All menus | `rofi` | `rofi` | `rofi` | `rofi` |
| `rofi-calc` | Calculator applet | `rofi-calc` | `rofi-calc` | `rofi-calc` | `rofi-calc` |
| `wl-clipboard` (`wl-copy`, `wl-paste`) | Copy emojis/colors/QR/OCR | `wl-clipboard` | `wl-clipboard` | `wl-clipboard` | `wl-clipboard` |
| `wtype` | Auto-paste / keyboard emulation | `wtype` | `wtype` | `wtype` | `wtype` |
| `jq` | JSON parsing (focus, MPRIS, QR…) | `jq` | `jq` | `jq` | `jq` |
| `ImageMagick` (`magick`/`convert`) | `side.jpg`/`powermenu.jpg`, OCR, wallpapers | `ImageMagick` | `imagemagick` | `ImageMagick` | `imagemagick` |
| `curl` | Wallhaven, music covers, Google Lens | `curl` | `curl` | `curl` | `curl` |
| `libnotify` (`notify-send`) | Notifications | `libnotify` | `libnotify-bin` | `libnotify` | `libnotify` |
| `glib` (`gsettings`) | Icon theme sync in `launcher.sh` | `glib` | `libglib2.0-bin` | `glib2` | `glib2` |
| `util-linux` (`last`, `rfkill`, `flock`, `setsid`) | Power menu, airplane mode, locking | `util-linux` | `util-linux` | `util-linux` | `util-linux` |
| `procps-ng` (`uptime`) | Power menu info | `procps-ng` | `procps` | `procps-ng` | `procps-ng` |
| `elogind` / `systemd` (`loginctl`) | Lock/suspend/logout/reboot/shutdown | `elogind` | `systemd` (base) | `systemd` (base) | `systemd` (base) |
| `xdg-utils` (`xdg-open`) | Open folders/links | `xdg-utils` | `xdg-utils` | `xdg-utils` | `xdg-utils` |
| `xclip` (optional fallback) | Clipboard on X11 | `xclip` | `xclip` | `xclip` | `xclip` |
| `python3` (only to rebuild emoji categories) | `emoji-rebuild-categories.py` | `python3` | `python3` | `python3` | `python3` |

**Fonts**
| Font | Needed for | Void Linux | Debian / Ubuntu | Fedora | Arch |
|---|---|---|---|---|---|
| JetBrainsMono Nerd Font | All UI icons/text | `nerd-fonts-ttf` | manual (nerd-fonts release) | `nerd-fonts-jetbrains-mono` | `ttf-jetbrains-mono-nerd` |
| Noto Color Emoji | Emoji rendering | `noto-fonts-emoji` | `fonts-noto-color-emoji` | `google-noto-color-emoji-fonts` | `noto-fonts-emoji` |
| Ubuntu | Tooltip/label font in `emoji.rasi` | `ttf-ubuntu-font-family` | `fonts-ubuntu` | `ubuntu-font-family` (or manual) | `ttf-ubuntu-font-family` |
| Feather icon font | Power menu glyphs (`font_desc="feather"`) | manual (`IcoMoon-Feather.ttf`) | manual | manual | manual |

Void one-liner for the core:

```bash
sudo xbps-install -S rofi rofi-calc wl-clipboard wtype jq ImageMagick curl \
  libnotify glib util-linux procps-ng elogind xdg-utils xclip \
  nerd-fonts-ttf noto-fonts-emoji ttf-ubuntu-font-family
```

### Feature / applet dependencies (optional)

| Feature | Binary / package | Void Linux | Debian / Ubuntu | Fedora | Arch |
|---|---|---|---|---|---|
| Wi-Fi, QR Wi-Fi, airplane | `nmcli` (NetworkManager) | `NetworkManager` | `network-manager` | `NetworkManager` | `networkmanager` |
| Bluetooth | `bluetoothctl` (BlueZ) | `bluez` | `bluez` | `bluez` | `bluez` |
| Volume | `wpctl` (PipeWire) or `pactl` (PulseAudio) | `wireplumber` / `pulseaudio` | `wireplumber` / `pulseaudio-utils` | `wireplumber` / `pulseaudio-utils` | `wireplumber` / `libpulse` |
| Brightness | `brightnessctl` | `brightnessctl` | `brightnessctl` | `brightnessctl` | `brightnessctl` |
| Night light | `wlsunset` | `wlsunset` | `wlsunset` | `wlsunset` | `wlsunset` |
| Battery / power | `upower` + `powerprofilesctl` | `upower` `power-profiles-daemon` | `upower` `power-profiles-daemon` | `upower` `power-profiles-daemon` | `upower` `power-profiles-daemon` |
| Battery terminal detail | `powertop` + `kitty` | `powertop` `kitty` | `powertop` `kitty` | `powertop` `kitty` | `powertop` `kitty` |
| Music | `playerctl` | `playerctl` | `playerctl` | `playerctl` | `playerctl` |
| Calendar | `khal` + `vdirsyncer` | `khal` `vdirsyncer` | `khal` `vdirsyncer` | `khal` `vdirsyncer` | `khal` `vdirsyncer` |
| Pomodoro sound | `paplay` (PulseAudio) or `pw-play` (PipeWire) | `pulseaudio` / `pipewire` | `pulseaudio-utils` / `pipewire-bin` | `pulseaudio-utils` / `pipewire-utils` | `pulseaudio` / `pipewire` |
| Color picker | `iris` | external binary (not packaged) | external binary | external binary | external binary |
| QR generation | `qrencode` | `qrencode` | `qrencode` | `qrencode` | `qrencode` |
| QR scan | `zbarimg` (`zbar`) | `zbar` | `zbar-tools` | `zbar` | `zbar` |
| Screenshots/OCR/Lens | `grim` + `slurp` | `grim` `slurp` | `grim` `slurp` | `grim` `slurp` | `grim` `slurp` |
| OCR | `tesseract` + languages | `tesseract-ocr` `tesseract-ocr-fra` `tesseract-ocr-eng` | `tesseract-ocr` `tesseract-ocr-fra` `tesseract-ocr-eng` | `tesseract` `tesseract-langpack-fra` `tesseract-langpack-eng` | `tesseract` `tesseract-data-fra` `tesseract-data-eng` |
| OCR translation (optional) | `trans` (translate-shell) | `translate-shell` | `translate-shell` | `translate-shell` | `translate-shell` |
| Screen recording | `gpu-screen-recorder` | `gpu-screen-recorder` | build from source / Flatpak | build from source / Flatpak | AUR `gpu-screen-recorder` |
| Wallpaper daemon | `awww` | `awww` | build from source | build from source | AUR/source |
| Theme colors | `matugen` | `matugen` | build from source | build from source | `matugen` (repo/AUR) |
| Wallhaven tab | `curl` + `jq` + `awww` + `matugen` | core + above | core + above | core + above | core + above |
| Caffeine | `swayidle` | `swayidle` | `swayidle` | `swayidle` | `swayidle` |
| Notifications / DND | `swaync` (`swaync-client`) | `SwayNotificationCenter` | `sway-notification-center` | `SwayNotificationCenter` | `swaync` |
| OSD (`mango/scripts/swayosd-focused.sh`) | `swayosd-client` | `SwayOSD` | upstream/source | upstream/source | `swayosd` |
| Screenshots (control center button) | Quickshell `quickScreenShot` | `quickshell` + quickScreenShot config | upstream/source | upstream/source | `quickshell` |
| Compositor IPC (focus/paste/recorder) | `mmsg` (mangoWM) or `umbriel` | `umbriel` / mangoWM source | upstream | upstream | upstream |
| System monitor button | `btop` + `kitty` | `btop` `kitty` | `btop` `kitty` | `btop` `kitty` | `btop` `kitty` |
| Linksy button | `flatpak` + app `mg.diary.linksy.Linksy` | `flatpak` | `flatpak` | `flatpak` | `flatpak` |
| Monitor GUI button | `python3` + `~/.config/mango/scripts/mangomon_gui.py` | `python3` | `python3` | `python3` | `python3` |

Void one-liner for all common applets:

```bash
sudo xbps-install -S NetworkManager bluez wireplumber brightnessctl wlsunset \
  upower power-profiles-daemon playerctl khal vdirsyncer grim slurp \
  tesseract-ocr tesseract-ocr-fra tesseract-ocr-eng qrencode zbar \
  gpu-screen-recorder swayidle SwayNotificationCenter SwayOSD \
  btop kitty flatpak translate-shell awww matugen
```

Notes:
- The scripts hardcode `~/.config/rofi` and `~/.config/mango/scripts/swayosd-focused.sh`. `swayosd-focused.sh` is optional, but if it is missing the applets that call it fall back to plain `notify-send` (or just skip OSD messages).
- `iris` is a local external color-picker binary (not in distro repositories). Without it, the color picker button does nothing.
- `gpu-screen-recorder`, `awww` and `matugen` are available natively on Void Linux; on Debian/Fedora/Arch fetch them from upstream or your distro/AUR repositories.
- Wallpaper paths (`~/Images/Wallpaper`) and video recording path (`~/Vidéos/ScreenRecords`) are currently hardcoded in scripts; adjust them if needed.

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
chmod +x "$HOME/.config/rofi/scripts/walls/"*.sh
```

---

## Keybindings (MangoWM Example)

```ini
# rofiLauncher
bindn=SUPER,space,spawn,bash $HOME/.config/rofi/scripts/launcher.sh
bindn=SUPER+ALT,space,spawn,bash $HOME/.config/rofi/scripts/style-toggle.sh

# Control Center
bindn=SUPER,C,spawn,bash $HOME/.config/rofi/scripts/control-center.sh

# rofiPowerMenu
bindn=SUPER,L,spawn,bash $HOME/.config/rofi/scripts/powermenu.sh

# rofiEmojiPicker
bindn=SUPER,period,spawn,bash $HOME/.config/rofi/scripts/emoji.sh

# Calculator / Wallpapers
bindn=SUPER,equal,spawn,bash $HOME/.config/rofi/scripts/calculator.sh
bindn=SUPER+ALT,W,spawn,bash $HOME/.config/rofi/scripts/rofipaper.sh local
```
