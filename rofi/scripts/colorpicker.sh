#!/usr/bin/env bash
## Color Picker : iris --pick + rofi format selector + wl-copy + swaync

theme="$HOME/.config/rofi/modules/applets/colorpicker.rasi"

hex_to_formats() {
	local hex="${1#\#}"
	local r=$((16#${hex:0:2}))
	local g=$((16#${hex:2:2}))
	local b=$((16#${hex:4:2}))

	awk -v hex="#${hex^^}" -v r="$r" -v g="$g" -v b="$b" '
	function round(x) { return int(x + 0.5) }
	function abs(x)   { return x < 0 ? -x : x }
	BEGIN {
		rn = r / 255.0; gn = g / 255.0; bn = b / 255.0
		max = rn; if (gn > max) max = gn; if (bn > max) max = bn
		min = rn; if (gn < min) min = gn; if (bn < min) min = bn
		d = max - min

		if (d == 0) {
			h = 0
		} else if (max == rn) {
			h = 60.0 * ((gn - bn) / d)
			if (h < 0) h += 360.0
		} else if (max == gn) {
			h = 60.0 * ((bn - rn) / d + 2.0)
		} else {
			h = 60.0 * ((rn - gn) / d + 4.0)
		}

		l = (max + min) / 2.0
		shsl = (d == 0) ? 0.0 : d / (1.0 - abs(2.0 * l - 1.0))

		v = max
		shsv = (max == 0) ? 0.0 : d / max

		k = 1.0 - max
		if (k >= 1.0) {
			c = 0; m = 0; y = 0
		} else {
			c = (1.0 - rn - k) / (1.0 - k)
			m = (1.0 - gn - k) / (1.0 - k)
			y = (1.0 - bn - k) / (1.0 - k)
		}

		printf "HEX   · %s\n", hex
		printf "RGB   · rgb(%d, %d, %d)\n", r, g, b
		printf "RGBA  · rgba(%d, %d, %d, 1.0)\n", r, g, b
		printf "HSL   · hsl(%d, %d%%, %d%%)\n", round(h), round(shsl * 100), round(l * 100)
		printf "HSLA  · hsla(%d, %d%%, %d%%, 1.0)\n", round(h), round(shsl * 100), round(l * 100)
		printf "HSV   · hsv(%d, %d%%, %d%%)\n", round(h), round(shsv * 100), round(v * 100)
		printf "CMYK  · cmyk(%d%%, %d%%, %d%%, %d%%)\n", round(c * 100), round(m * 100), round(y * 100), round(k * 100)
	}'
}

picked="$(iris -z 8 -r 125 --pick --copy  2>/dev/null)" || exit 0
[[ $picked =~ ^#[[:xdigit:]]{6}$ ]] || exit 1

hex_upper="#${picked#\#}"
hex_upper="${hex_upper^^}"

# Couleur prélevée : on ferme le control center (ou tout autre rofi encore ouvert),
# sinon le menu des formats ne peut pas s'afficher. Le script, lui, continue.
rofi_gone() {
	local _
	for _ in {1..25}; do
		pgrep -x rofi >/dev/null 2>&1 || return 0
		sleep 0.02
	done
	return 1
}
if pgrep -x rofi >/dev/null 2>&1; then
	pkill -x rofi
	rofi_gone || { pkill -KILL -x rofi; rofi_gone; }
fi

choice="$(hex_to_formats "$hex_upper" | rofi -dmenu -i -theme "$theme" \
	-p "$hex_upper" \
	-mesg "Picked color : $hex_upper · Click a format to copy" \
	-me-select-entry '' -me-accept-entry MousePrimary)" || exit 0

[[ -n $choice ]] || exit 0
value="${choice#*· }"

printf '%s' "$value" | wl-copy
command -v notify-send >/dev/null 2>&1 && \
	notify-send -u low "Code Color copied to the clipboard" "$value"