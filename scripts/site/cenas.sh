#!/usr/bin/env bash
# Grava as cenas do site e das apresentações sobre as bancadas de
# demonstração (scripts/site/demo.sh): agentes de verdade, Claude Code de
# verdade, a janela do app dev gravada pela ScreenCaptureKit.
#
#   scripts/site/cenas.sh <pasta-de-saída> [canvas|chat|maestro|telas]...
#
# Sem cena nomeada, grava todas, na ordem. Cada cena sai como <cena>.mp4 bruto
# (tempo real) e PNGs em telas/; a edição (acelerar, cortar) é do video.swift.
# Gasta tokens da assinatura em CLAUDE_CONFIG: a rodada inteira custa uns
# poucos dólares.
#
# O app dev é o de sempre com o gravacao.patch aplicado (git apply
# scripts/site/gravacao.patch; ui/scripts/make.sh profile dev; git checkout
# ui): tira da barra o botão do navegador, que saiu do produto, faz o /shot
# capturar em 2× numa tela 1× e deixa a janela por cima das outras (coberta,
# ela para de desenhar e o vídeo congela). Não vai para commit.
set -euo pipefail

OUT=${1:?pasta de saída}
shift
[ $# -gt 0 ] || set -- canvas chat maestro telas

HERE=$(cd "$(dirname "$0")" && pwd)
HOME_DIR=/Users/Shared/egeon-demo/home
SOCK="$HOME_DIR/sock"
LOG="$HOME_DIR/egeon.log"
BIN="$OUT/bin"
mkdir -p "$OUT/telas" "$BIN"

# O swiftc avisa de API descontinuada a cada compilação: o log só aparece se
# ele falhar.
for tool in gravar video; do
  swiftc -O "$HERE/$tool.swift" -o "$BIN/$tool" 2>"$BIN/$tool.log" || { cat "$BIN/$tool.log" >&2; exit 1; }
done
python3 -c 'import PIL' 2>/dev/null || { echo "erro: a cena telas recorta os cards com o Pillow (pip install pillow)" >&2; exit 1; }

# Com a tela dormindo o app para de desenhar (decisão 73) e o vídeo congela; a
# rodada leva mais que o tempo de a tela dormir sem ninguém mexer.
caffeinate -d -w $$ &

eg() { curl -s --unix-socket "$SOCK" "http://eg/$1"; }
# `raw` chega como se você tivesse digitado: o `task` põe a marca [ED] e um
# "Aplique no código.", que aparecem no balão do chat.
dispatch() {
  python3 -c 'import json,sys; print(json.dumps({"target": sys.argv[1], "kind": "raw", "text": sys.argv[2]}))' "$1" "$2" \
    | curl -s --unix-socket "$SOCK" -X POST http://eg/dispatch -H 'content-type: application/json' -d @- >/dev/null
}
shot() { eg "shot?target=window" >/dev/null; cp "$HOME_DIR/shots/window.png" "$OUT/telas/$1.png"; }
# A janela da demo, e não o dev de quem trabalha: o mesmo bundle pode estar
# aberto com ~/.egeon-next-dev, e gravar ou redimensionar esse expõe a bancada real.
APP_BIN=$(cd "$HERE/../../ui/build" && pwd)"/EgeonDeck Next Dev.app/Contents/MacOS/EgeonDeck Next"
pid() {
  local p
  for p in $(pgrep -f "$APP_BIN" || true); do
    [ "$(ps -o comm= -p "$p")" = "$APP_BIN" ] || continue
    ps eww -p "$p" | grep -qF "EGEON_HOME=$HOME_DIR" && { echo "$p"; return 0; }
  done
  echo "erro: a janela da demo não está aberta" >&2
  return 1
}

# O fim de uma cena: o agente que recebeu o pedido parou ao menos uma vez
# depois de <desde> (linha do log) e o log ficou quieto por <segundos>.
done_after() {
  local target=$1 since=$2 want=$3
  for _ in $(seq 1 300); do
    tail -n +"$since" "$LOG" | grep -qF "gancho[$target]: stop" && break
    sleep 2
  done
  quiet "$want"
}

# O log parou de crescer por <segundos> seguidos: todo mundo terminou o turno.
quiet() {
  local want=${1:-30} last="" still=0
  for _ in $(seq 1 240); do
    local now
    now=$(wc -l <"$LOG")
    if [ "$now" = "$last" ]; then still=$((still + 2)); else still=0; fi
    last=$now
    [ "$still" -ge "$want" ] && return
    sleep 2
  done
}

record_start() {
  "$BIN/gravar" --pid "$(pid)" --out "$OUT/$1.mp4" --seconds 600 --scale 1 >"$OUT/$1.log" 2>&1 &
  RECORDER=$!
  sleep 2
}
record_stop() {
  touch "$OUT/$1.mp4.stop"
  wait "$RECORDER" || echo "aviso: a gravação de $1 falhou" >&2
  cat "$OUT/$1.log"
}

boot() {
  CLAUDE_CONFIG=${CLAUDE_CONFIG:-$HOME/.claude} "$HERE/demo.sh" reset >/dev/null
  for _ in $(seq 1 30); do [ -S "$SOCK" ] && eg targets >/dev/null 2>&1 && break; sleep 1; done
  # O canvas enquadra e centraliza os cards quando a bancada abre com o app:
  # a janela precisa já estar em 1600×1000. O macOS devolve o tamanho da
  # última vez; na primeira, o ajuste abaixo vale para a rodada seguinte.
  local p
  p=$(pid)
  # A Acessibilidade às vezes não enxerga a janela de um processo recém-aberto;
  # aí vale o tamanho que o macOS restaurou da última vez.
  for _ in $(seq 1 10); do
    osascript -e "tell application \"System Events\" to tell (first process whose unix id is $p) to get size of window 1" >/dev/null 2>&1 && break
    sleep 1
  done
  osascript -e "tell application \"System Events\" to tell (first process whose unix id is $p) to set position of window 1 to {900, 180}" \
    -e "tell application \"System Events\" to tell (first process whose unix id is $p) to set size of window 1 to {1600, 1000}" >/dev/null 2>&1 \
    || echo "aviso: não deu para ajustar a janela; segue no tamanho em que abriu" >&2
  # Os agentes sobem e o Claude Code desenha o cabeçalho.
  sleep 12
  eg "sidebar?collapsed=1" >/dev/null
}

# A cena do canvas sempre recomeça a demo do zero; as outras continuam o que
# a anterior deixou, e só sobem a demo se ela não estiver aberta.
up() { [ -S "$SOCK" ] && eg targets >/dev/null 2>&1 || boot; }

for cena in "$@"; do
  case "$cena" in
    canvas)
      boot
      record_start canvas
      since=$(( $(wc -l <"$LOG") + 1 ))
      dispatch loja/maestro "Quero filtro por categoria na vitrine (web/src/Vitrine.tsx) e uma rota POST /pedidos na API (api/src/rotas.ts). Divida: o front faz a vitrine, o back faz a rota, e cada um pede revisão ao revisor antes de terminar. Mudanças pequenas, sem instalar nada, sem commit."
      done_after loja/maestro "$since" 24
      shot canvas
      record_stop canvas
      ;;
    chat)
      up
      eg "layout?mode=chat" >/dev/null
      sleep 2
      record_start chat
      since=$(( $(wc -l <"$LOG") + 1 ))
      dispatch loja/maestro "Agora peça ao back um teste com node --test para a rota POST /pedidos (api/src/rotas.test.ts) e ao front um estado vazio na vitrine quando o filtro não acha nada. Revisão do revisor nos dois, sem commit."
      done_after loja/maestro "$since" 24
      shot chat
      record_stop chat
      eg "layout?mode=canvas" >/dev/null
      ;;
    maestro)
      up
      eg "activate?target=vitrine" >/dev/null
      sleep 6
      record_start maestro
      since=$(( $(wc -l <"$LOG") + 1 ))
      dispatch vitrine/maestro "Monte esta bancada com egeon apply: um agente front (vitrine em React, sonnet), um back (API de pedidos, sonnet) e um revisor (opus, esforço alto) que revisa os dois antes de qualquer commit, com arestas de ida e volta entre front-revisor e back-revisor. Só monte, sem mexer nas regras da bancada; não mande tarefa a ninguém ainda."
      done_after vitrine/maestro "$since" 10
      record_stop maestro
      ;;
    telas)
      up
      eg "activate?target=loja" >/dev/null
      sleep 2
      eg "layout?mode=canvas" >/dev/null
      sleep 3
      eg "sidebar?collapsed=0" >/dev/null
      sleep 2
      shot gaveta
      eg "sidebar?collapsed=1" >/dev/null
      sleep 2
      shot canvas-fim
      # O recorte de cada card sai da tela inteira em 2×, pela geometria que o
      # app informa (coordenadas de tela; a captura começa no canto da janela).
      eg geometry >"$OUT/geometria.json"
      python3 - "$OUT" <<'PY2'
import json, sys
from PIL import Image
out = sys.argv[1]
geo = json.load(open(f"{out}/geometria.json"))
shot = Image.open(f"{out}/telas/canvas-fim.png")
scale = shot.width / geo["canvasOnScreen"]["w"]
left = geo["canvasOnScreen"]["x"]
top = geo["canvasOnScreen"]["y"] - (shot.height / scale - geo["canvasOnScreen"]["h"])
for node in geo["nodes"]:
    f = node["screenFrame"]
    box = [round((f["x"] - left) * scale), round((f["y"] - top) * scale),
           round((f["x"] - left + f["w"]) * scale), round((f["y"] - top + f["h"]) * scale)]
    shot.crop(box).save(f"{out}/telas/card-{node['id']}.png")
    print(node["id"], box)
PY2
      ;;
    *) echo "cena desconhecida: $cena" >&2; exit 1 ;;
  esac
done
echo "pronto: $OUT"
