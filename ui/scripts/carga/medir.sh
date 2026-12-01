#!/bin/bash
# Teste de carga da UI (integration_test/load_main.dart): abre a janela do app
# na tela de quem roda. Monta uma pasta de dados nova com N terminais
# (EGEON_CARGA_N, padrão 20),
# compila a UI em profile e roda o roteiro, que fecha o app sozinho.
#   scripts/carga/medir.sh <rótulo> <caminho do egeon-app>
# Resultado: <pasta>/carga-<rótulo>.json (pasta: EGEON_CARGA_HOME, padrão /tmp/egl).
set -euo pipefail
label=${1:?rótulo}
core=${2:?caminho do egeon-app}
# Nunca o EGEON_HOME herdado: num terminal do Egeon ele aponta o app em uso.
home=${EGEON_CARGA_HOME:-/tmp/egl}
ui=$(cd "$(dirname "$0")/../.." && pwd)
count=${EGEON_CARGA_N:-20}

case "$home" in /tmp/*) ;; *) echo "EGEON_HOME fora de /tmp: recuso" >&2; exit 1 ;; esac
rm -rf "$home"
mkdir -p "$home/proj"
python3 - "$home" "$count" <<'PY'
import json, sys
home, count = sys.argv[1], int(sys.argv[2])
json.dump([{"id": "d2368a20", "name": "Geral", "projects": [
    {"id": "9c1eb2d3", "name": "carga", "path": f"{home}/proj"}]}],
    open(f"{home}/workspaces.json", "w"), indent=2)
cols = 5
nodes = [{"id": f"t{i+1}", "type": "shell", "x": 40 + (i % cols) * 760,
          "y": 40 + (i // cols) * 500, "w": 720, "h": 460} for i in range(count)]
json.dump([{"id": "c4a9a000", "name": "carga", "path": f"{home}/proj",
            "project": "9c1eb2d3", "color": "blue", "tabOrder": 0,
            "tabActive": True, "nodes": nodes}],
          open(f"{home}/workbenches.json", "w"), indent=2)
PY

cd "$ui"
fvm flutter build macos --profile -t integration_test/load_main.dart >"$home/build.log" 2>&1
app=$(ls -d build/macos/Build/Products/Profile/*.app | head -1)
EGEON_HOME="$home" EGEON_APP_BIN="$core" EGEON_CARGA_ROTULO="$label" EGEON_CARGA_N="$count" \
  "$app/Contents/MacOS/$(basename "$app" .app)" >"$home/app.log" 2>&1 || true
cat "$home/carga-$label.json"
