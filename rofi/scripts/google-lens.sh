#!/usr/bin/env bash
## Google Lens : sélection de zone (slurp + grim) → upload anonyme → lens.google.com
##
## Optimisations :
##   - capture en JPEG (encodage bien plus rapide que le PNG, fichier plus léger à envoyer)
##   - les 3 hébergeurs sont sollicités EN PARALLÈLE : le premier qui répond gagne,
##     le navigateur s'ouvre aussitôt et les autres envois sont annulés
##   - plus d'attente cumulée en cas d'hébergeur lent ou en panne

set -u
set -m   # chaque job d'arrière-plan a son propre groupe de processus (annulation propre)

notify() {
	command -v notify-send >/dev/null 2>&1 && notify-send -u low "Google Lens" "$1" &
	disown 2>/dev/null
}

for dep in slurp grim curl jq; do
	command -v "$dep" >/dev/null 2>&1 || { notify "Dépendance manquante : $dep"; exit 1; }
done

opener="${BROWSER:-xdg-open}"   # astuce : `export BROWSER=firefox` évite le script xdg-open (plus lent)
command -v "${opener%% *}" >/dev/null 2>&1 || { notify "Dépendance manquante : $opener"; exit 1; }

# Dossier temporaire en RAM si possible
dir="$(mktemp -d "${XDG_RUNTIME_DIR:-/tmp}/google-lens.XXXXXX")" || exit 1
img="$dir/capture.jpg"
cleanup() {
	local pid
	for pid in $(jobs -p); do kill -TERM -- "-$pid" 2>/dev/null; done
	rm -rf -- "$dir"
}
trap cleanup EXIT

region="$(slurp 2>/dev/null)" || exit 0
[[ -n $region ]] || exit 0

grim -t jpeg -q 90 -g "$region" "$img" || { notify "Échec de la capture d'écran"; exit 1; }

UA='Mozilla/5.0'
CURL=(curl -sS -f -A "$UA" --connect-timeout 3 --max-time 20)
CURL_NOFAIL=(curl -sS -A "$UA" --connect-timeout 3 --max-time 20)

upload_uguu() {
	local resp url st
	if ! resp=$("${CURL[@]}" -F "files[]=@$img" 'https://uguu.se/upload' 2>/dev/null); then
		st=$?
		[[ $st == 22 ]] || return 1
		resp=$("${CURL_NOFAIL[@]}" -F "files[]=@$img" 'https://uguu.se/upload.php' 2>/dev/null) || return 1
	fi
	url=$(jq -r '.files[0].url // empty' <<<"$resp" 2>/dev/null)
	[[ $url == http* ]] && printf '%s\n' "$url"
}

upload_pomf() {
	local resp url
	resp=$("${CURL[@]}" -F "files[]=@$img" 'https://pomf.lain.la/upload.php' 2>/dev/null) || return 1
	url=$(jq -r '.files[0].url // empty' <<<"$resp" 2>/dev/null)
	[[ $url == http* ]] && printf '%s\n' "$url"
}

upload_catbox() {
	local resp
	resp=$(curl -sS -f --connect-timeout 3 --max-time 20 \
		-F "reqtype=fileupload" -F "fileToUpload=@$img" \
		'https://catbox.moe/user/api.php' 2>/dev/null) || return 1
	[[ $resp == http* ]] && printf '%s\n' "$resp"
}

notify "Envoi de l'image vers Google Lens…"

hosts=(uguu pomf catbox)
for h in "${hosts[@]}"; do
	"upload_$h" >"$dir/$h.url" 2>/dev/null &
done

# Attend le premier hébergeur qui renvoie une URL valide
url=""
while [[ -z $url ]]; do
	wait -n
	st=$?
	for h in "${hosts[@]}"; do
		if [[ -s $dir/$h.url ]]; then
			url="$(<"$dir/$h.url")"
			[[ $url == http* ]] && break
			url=""
		fi
	done
	(( st == 127 )) && break   # plus aucun job en cours
done

if [[ $url == http* ]]; then
	# setsid : le navigateur survit à la fin du script
	setsid -f $opener "https://lens.google.com/uploadbyurl?url=$url" >/dev/null 2>&1
else
	notify "Échec de l'envoi de l'image"
	exit 1
fi