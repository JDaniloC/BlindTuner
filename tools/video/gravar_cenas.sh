#!/usr/bin/env bash
# Grava as cenas animadas num MP4 de 1920x1080 (desktop), na ordem da história, com som e legendas.
# Uso: tools/video/gravar_cenas.sh [caminho absoluto da saida.mp4] [id da cena ...]
set -euo pipefail

raiz="$(cd "$(dirname "$0")/../.." && { pwd -W 2>/dev/null || pwd; })"
saida="${1:-$raiz/art_work/video/cenas.mp4}"
[ $# -gt 0 ] && shift
cfg="$raiz/godot/override.cfg"
avi="${saida%.mp4}.avi"

[ -e "$cfg" ] && { echo "$cfg já existe; não vou sobrescrever" >&2; exit 1; }
trap 'rm -f "$cfg" "$avi"' EXIT
mkdir -p "$(dirname "$saida")"

# O modo de gravação do Godot ignora --resolution: o tamanho da janela vem do projeto.
printf '[display]\nwindow/size/window_width_override=1920\nwindow/size/window_height_override=1080\n' > "$cfg"
godot --path "$raiz/godot" --fixed-fps 30 --write-movie "$avi" -s tools/gravar_cenas.gd -- "$@" < /dev/null
ffmpeg -v error -y -i "$avi" -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p -c:a aac -b:a 192k -movflags +faststart "$saida"
echo "vídeo em $saida"
