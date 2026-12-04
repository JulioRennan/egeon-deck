#!/bin/bash
# Teste de carga da UI (integration_test/load_main.dart): abre a janela do app
# na tela de quem roda. Monta uma pasta de dados nova com B bancadas
# (EGEON_CARGA_BANCADAS, padrão 1) de N terminais cada (EGEON_CARGA_N, padrão 20),
# compila a UI em profile e roda o roteiro, que fecha o app sozinho.
# EGEON_CARGA_TIPO=agente troca os shells por agentes Claude Code em haiku, na
# pasta de configuração EGEON_CARGA_CLAUDE (gasta tokens da conta dela).
#   scripts/carga/medir.sh <rótulo> <caminho do egeon-app>
# Resultado: <pasta>/carga-<rótulo>.json (pasta: EGEON_CARGA_HOME, padrão /tmp/egl).
set -euo pipefail
label=${1:?rótulo}
core=${2:?caminho do egeon-app}
# Nunca o EGEON_HOME herdado: num terminal do Egeon ele aponta o app em uso.
home=${EGEON_CARGA_HOME:-/tmp/egl}
ui=$(cd "$(dirname "$0")/../.." && pwd)
count=${EGEON_CARGA_N:-20}
benches=${EGEON_CARGA_BANCADAS:-1}
kind=${EGEON_CARGA_TIPO:-shell}
claude_config=${EGEON_CARGA_CLAUDE:-}
[ "$kind" = agente ] && [ -z "$claude_config" ] && { echo "EGEON_CARGA_TIPO=agente pede EGEON_CARGA_CLAUDE" >&2; exit 1; }

case "$home" in /tmp/*) ;; *) echo "EGEON_HOME fora de /tmp: recuso" >&2; exit 1 ;; esac
rm -rf "$home"
mkdir -p "$home/proj"
python3 - "$home" "$count" "$benches" "$kind" "$claude_config" <<'PY'
import json, sys
home, count, benches = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
kind, claude_config = sys.argv[4], sys.argv[5]
extra = ({"type": "agent", "agent": "claude", "model": "haiku",
          "config": claude_config} if kind == "agente" else {"type": "shell"})
json.dump([{"id": "d2368a20", "name": "Geral", "projects": [
    {"id": "9c1eb2d3", "name": "carga", "path": f"{home}/proj"}]}],
    open(f"{home}/workspaces.json", "w"), indent=2)
cols = 5
nodes = [{"id": f"t{i+1}", **extra, "x": 40 + (i % cols) * 760,
          "y": 40 + (i // cols) * 500, "w": 720, "h": 460} for i in range(count)]
json.dump([{"id": f"c4a9a00{b}", "name": "carga" if b == 0 else f"carga{b+1}",
            "path": f"{home}/proj", "project": "9c1eb2d3", "color": "blue",
            "tabOrder": b, "tabActive": True, "nodes": nodes}
           for b in range(benches)],
          open(f"{home}/workbenches.json", "w"), indent=2)
PY

cd "$ui"
if [ "$(uname)" = Linux ]; then
  fvm flutter build linux --profile -t integration_test/load_main.dart >"$home/build.log" 2>&1
  bin=$(ls build/linux/*/profile/bundle/egeon_deck 2>/dev/null | head -1 || true)
  [ -n "$bin" ] || { echo "executável do bundle não achado (veja $home/build.log)" >&2; exit 1; }
else
  fvm flutter build macos --profile -t integration_test/load_main.dart >"$home/build.log" 2>&1
  app=$(ls -d build/macos/Build/Products/Profile/*.app | head -1)
  bin="$app/Contents/MacOS/$(basename "$app" .app)"
fi
EGEON_HOME="$home" EGEON_APP_BIN="$core" EGEON_CARGA_ROTULO="$label" EGEON_CARGA_TIPO="$kind" EGEON_CARGA_BANCADAS="$benches" EGEON_CARGA_N="$((count * benches))" \
  "$bin" >"$home/app.log" 2>&1 || true
cat "$home/carga-$label.json"
