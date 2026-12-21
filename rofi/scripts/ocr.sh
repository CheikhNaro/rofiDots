#!/usr/bin/env bash
## OCR : sélection de région → capture → Tesseract → presse-papiers + résultat Rofi

set -u

theme="$HOME/.config/rofi/modules/applets/ocr.rasi"
ocr_lang=""
ocr_result=""
tmp_preprocessed=""
tmp_noise=""
progress_pid=""

notify() {
	command -v notify-send >/dev/null 2>&1 && notify-send -u low "OCR" "$1"
}

pango_escape() {
	printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

menu_input() {
	local prompt="$1" message="$2"
	shift 2
	printf '%s\n' "$@" | rofi -dmenu -i -no-custom -p "$prompt" -mesg "$message" \
		-theme "$theme" \
		-theme-str 'inputbar { children: [ "prompt", "entry" ]; }' \
		-me-select-entry '' -me-accept-entry MousePrimary
}

show_translation_progress() {
	local message="$1"
	rofi -dmenu -i -no-custom -p "Optical Character Recognition" -mesg "$message" \
		-theme "$theme" \
		-theme-str 'inputbar { children: [ "prompt", "entry" ]; }' \
		-me-select-entry '' -me-accept-entry MousePrimary \
		<<< "Traduction en cours…" &
	progress_pid=$!
}

stop_translation_progress() {
	[[ -n $progress_pid ]] || return 0
	kill "$progress_pid" 2>/dev/null || true
	wait "$progress_pid" 2>/dev/null || true
	progress_pid=""
}

run_ocr() {
	tesseract "$1" stdout -l "$ocr_lang" --psm "$2" --oem 1 2>/dev/null
}

count_chars() {
	printf '%s' "$1" | tr -d '[:space:]' | wc -c
}

recognize_image() {
	local image="$1" requested available code width=0 height=0 area psm=3 mean
	local text best_text best_len text_len
	local -a language_parts=() valid_languages=() resize_args=()

	requested="${ROFI_OCR_LANG:-fra+eng}"
	available="$(tesseract --list-langs 2>/dev/null | tail -n +2)" || return 1
	IFS='+' read -r -a language_parts <<< "$requested"
	for code in "${language_parts[@]}"; do
		[[ $code == osd || -z $code ]] && continue
		if grep -Fqx "$code" <<<"$available"; then
			valid_languages+=("$code")
		fi
	done
	(( ${#valid_languages[@]} > 0 )) || return 2
	ocr_lang="$(IFS=+; printf '%s' "${valid_languages[*]}")"

	read -r width height < <(magick identify -format '%w %h\n' "$image" 2>/dev/null) || {
		width=0
		height=0
	}
	area=$((width * height))
	if (( height > 0 && height < 30 )); then
		resize_args=(-resize 400%)
	elif (( area < 50000 || width < 200 )); then
		resize_args=(-resize 200%)
	fi
	if (( height > 0 && width > height * 8 )); then
		psm=7
	elif (( area < 60000 )); then
		psm=6
	fi

	tmp_preprocessed="$(mktemp "${TMPDIR:-/tmp}/rofi-ocr-processed.XXXXXX.pnm")" || return 1
	tmp_noise="$(mktemp "${TMPDIR:-/tmp}/rofi-ocr-noise.XXXXXX.pnm")" || return 1
	magick "$image" "${resize_args[@]}" -colorspace Gray -normalize \
		-contrast-stretch 2%x1% -sharpen 0x1.5 +repage "$tmp_preprocessed" 2>/dev/null || return 1
	mean="$(magick "$tmp_preprocessed" -format '%[fx:mean]' info: 2>/dev/null)" || return 1
	if awk -v value="$mean" 'BEGIN { exit !(value < 0.4) }'; then
		magick "$tmp_preprocessed" -negate "$tmp_preprocessed" 2>/dev/null || return 1
	fi
	magick "$tmp_preprocessed" -median 1 "$tmp_noise" 2>/dev/null || return 1

	text="$(run_ocr "$tmp_preprocessed" "$psm")" || text=""
	best_text="$text"
	best_len="$(count_chars "$best_text")"
	if (( best_len < 4 || psm != 6 )); then
		text="$(run_ocr "$tmp_noise" 6)" || text=""
		text_len="$(count_chars "$text")"
		if (( text_len > best_len )); then
			best_text="$text"
			best_len="$text_len"
		fi
	fi
	if (( best_len < 4 )); then
		text="$(run_ocr "$tmp_noise" 4)" || text=""
		text_len="$(count_chars "$text")"
		if (( text_len > best_len )); then
			best_text="$text"
			best_len="$text_len"
		fi
	fi
	if (( best_len < 4 )); then
		magick "$tmp_preprocessed" -threshold 85% "$tmp_noise" 2>/dev/null || return 1
		text="$(run_ocr "$tmp_noise" 11)" || text=""
		text_len="$(count_chars "$text")"
		if (( text_len > best_len )); then
			best_text="$text"
		fi
	fi
	ocr_result="$best_text"
}

for dep in slurp grim wl-copy rofi magick tesseract; do
	if ! command -v "$dep" >/dev/null 2>&1; then
		notify "Dépendance manquante : $dep"
		exit 1
	fi
done

if ! tmp_img="$(mktemp "${TMPDIR:-/tmp}/rofi-ocr.XXXXXX.png")"; then
	notify "Impossible de créer le fichier temporaire OCR"
	exit 1
fi
cleanup() {
	local file
	stop_translation_progress
	for file in "$tmp_img" "$tmp_preprocessed" "$tmp_noise"; do
		[[ -n $file ]] && rm -f -- "$file"
	done
}
trap cleanup EXIT

region="$(slurp 2>/dev/null)" || exit 0
[[ -n $region ]] || exit 0

if ! grim -g "$region" "$tmp_img"; then
	notify "Échec de la capture d'écran"
	exit 1
fi

if recognize_image "$tmp_img"; then
	text="$ocr_result"
	:
else
	status=$?
	if [[ $status == 2 ]]; then
		notify "Langue OCR indisponible : ${ROFI_OCR_LANG:-fra+eng}"
	else
		notify "Échec de la reconnaissance OCR"
	fi
	exit 1
fi

if [[ -z $(printf '%s' "$text" | tr -d '[:space:]') ]]; then
	notify "Aucun texte détecté"
	exit 0
fi

escaped_text="$(pango_escape "$text")"
translated=""
translated_language=""
languages=(
	"English:en"
	"العربية:ar"
	"Français:fr"
	"Deutsch:de"
	"Español:es"
	"中文:zh"
	"日本語:ja"
	"Русский:ru"
	"Português:pt"
	"Italiano:it"
	"Türkçe:tr"
	"فارسی:fa"
	"עברית:he"
	"اردو:ur"
)
language_labels=()
for language in "${languages[@]}"; do
	language_labels+=("${language%%:*}")
done

while true; do
	menu_message="$escaped_text"
	actions=("Copier le texte original" "Traduire le texte")
	if [[ -n $translated ]]; then
		escaped_translation="$(pango_escape "$translated")"
		menu_message="$(printf '<span weight="bold">Texte original</span>\n%s\n\n<span weight="bold">Traduction · %s</span>\n%s' \
			"$escaped_text" "$translated_language" "$escaped_translation")"
		actions+=("Copier la traduction")
	fi
	action="$(menu_input "Optical Character Recognition" "$menu_message" "${actions[@]}")" || exit 0
	case "$action" in
		"Copier le texte original")
			if printf '%s' "$text" | wl-copy; then
				notify "Texte OCR copié"
				exit 0
			fi
			notify "Impossible de copier le texte reconnu"
			exit 1
			;;
		"Copier la traduction")
			if printf '%s' "$translated" | wl-copy; then
				notify "Traduction copiée · $translated_language"
				exit 0
			fi
			notify "Impossible de copier la traduction"
			exit 1
			;;
		"Traduire le texte")
			if ! command -v trans >/dev/null 2>&1; then
				notify "Dépendance manquante : translate-shell"
				continue
			fi
			language_label="$(menu_input "Langue cible" "$escaped_text" "${language_labels[@]}")" || continue
			target=""
			for language in "${languages[@]}"; do
				if [[ ${language%%:*} == "$language_label" ]]; then
					target="${language#*:}"
					break
				fi
			done
			[[ -n $target ]] || continue
			translated=""
			translated_language=""
			progress_message="$(printf '<span weight="bold">Texte original</span>\n%s\n\n<span weight="bold">Traduction en cours…</span>' \
				"$escaped_text")"
			show_translation_progress "$progress_message"
			translation_status=0
			translated="$(timeout 20s trans -brief -no-bidi -to "$target" "$text" 2>/dev/null)" || translation_status=$?
			stop_translation_progress
			if (( translation_status != 0 )); then
				notify "Échec de la traduction (réseau ou délai dépassé)"
				continue
			fi
			translated="$(printf '%s' "$translated" | sed -e 's/^\xef\xbb\xbf//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
			if [[ -z $(printf '%s' "$translated" | tr -d '[:space:]') ]]; then
				notify "La traduction est vide"
				continue
			fi
			translated_language="$language_label"
			;;
	esac
done
