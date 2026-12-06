#!/usr/bin/env bash
# Leva o que o cenas.sh gravou para site/assets: os vídeos acelerados até a
# duração de cada um, um poster por vídeo e as telas em JPEG.
#
#   scripts/site/montar.sh <pasta-das-cenas>
set -euo pipefail

IN=${1:?pasta das cenas}
HERE=$(cd "$(dirname "$0")" && pwd)
ASSETS="$HERE/../../site/assets"
VIDEO="$IN/bin/video"
[ -x "$VIDEO" ] || swiftc -O "$HERE/video.swift" -o "$VIDEO"

duration() { "$VIDEO" info "$1" | python3 -c 'import json,sys; print(json.load(sys.stdin)["duration"])'; }

jpeg() {
  # 2200 px: nítido na tela de alta densidade sem pesar a página.
  sips -Z "${3:-2200}" -s format jpeg -s formatOptions 82 "$1" --out "$2" >/dev/null
}

# <cena> <saída> <segundos no site> [<corte-início> <corte-fim>]: o bruto
# vira um só, sem o trecho cortado, acelerado por igual até caber na duração.
clip() {
  local raw="$IN/$1.mp4" out="$ASSETS/$2.mp4" target=$3 cut_start=${4:-} cut_end=${5:-}
  local total factor
  total=$(duration "$raw")
  if [ -n "$cut_start" ]; then
    factor=$(python3 -c "print(max(1.0, ($total - ($cut_end - $cut_start)) / $target))")
    "$VIDEO" editar "$out" 1440 "$raw:0:$cut_start:$factor" "$raw:$cut_end:-1:$factor" >/dev/null
  else
    factor=$(python3 -c "print(max(1.0, $total / $target))")
    "$VIDEO" editar "$out" 1440 "$raw:0:-1:$factor" >/dev/null
  fi
  # Acima de 5,5 MB o vídeo pesa na primeira visita: recodifica no bitrate que
  # cabe nesse teto.
  local bytes
  bytes=$("$VIDEO" info "$out" | python3 -c 'import json,sys; print(json.load(sys.stdin)["bytes"])')
  if [ "$bytes" -gt 5500000 ]; then
    local kbps
    kbps=$(python3 -c "print(int(5200000 * 8 / 1000 / $(duration "$out")))")
    "$VIDEO" comprimir "$out" "$IN/$2-comprimido.mp4" "$kbps" >/dev/null
    mv "$IN/$2-comprimido.mp4" "$out"
  fi
  # O poster é o fim da cena: a bancada com o trabalho feito, não a tela vazia
  # do começo.
  local poster_at
  poster_at=$(python3 -c "print(max(0.0, $(duration "$out") - 0.5))")
  "$VIDEO" quadro "$out" "$poster_at" "$IN/$2-poster.png" >/dev/null
  jpeg "$IN/$2-poster.png" "$ASSETS/$2.jpg" 1440
  echo "$2.mp4: $("$VIDEO" info "$out")"
}

clip canvas hero 26
clip chat chat 22
# Os cards que o maestro cria sobem de novo quando ele liga as arestas, e a
# retomada mostra "No conversation found" por um segundo e meio antes de abrir
# conversa nova; o corte tira esse trecho (o tempo muda a cada gravação: confira
# os quadros perto do nascimento dos cards).
clip maestro maestro 16 "${MAESTRO_CORTE_INICIO:-24.2}" "${MAESTRO_CORTE_FIM:-26.5}"

T="$IN/telas"
jpeg "$T/canvas.png" "$ASSETS/shot-canvas.jpg"
jpeg "$T/canvas-fim.png" "$ASSETS/shot-canvas-fim.jpg"
jpeg "$T/chat.png" "$ASSETS/shot-chat.jpg"
jpeg "$T/gaveta.png" "$ASSETS/shot-gaveta.jpg"
# Os cards saem do canvas no tamanho do documento: dobra para a tela densa.
for card in front revisor; do
  sips -Z 1240 -s format jpeg -s formatOptions 88 "$T/card-$card.png" --out "$ASSETS/card-$card.jpg" >/dev/null
done
ls -la "$ASSETS"
