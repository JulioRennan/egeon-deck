#!/bin/bash
# O teste de carga dentro do app DEV, em profile, para acompanhar na tela: põe
# B bancadas de N terminais (carga, carga2…) em ~/.egeon-next-dev ao lado das
# suas, sobe o dev com o roteiro de integration_test/load_main.dart e espera
# ele medir e fechar. Variáveis as do medir.sh (EGEON_CARGA_N, _BANCADAS,
# _TIPO, _CLAUDE).
#   scripts/carga/dev.sh <rótulo>
# Resultado: ~/.egeon-next-dev/carga-<rótulo>.json
set -euo pipefail
label=${1:?rótulo}
ui=$(cd "$(dirname "$0")/../.." && pwd)
home="$HOME/.egeon-next-dev"
count=${EGEON_CARGA_N:-10}
benches=${EGEON_CARGA_BANCADAS:-3}
kind=${EGEON_CARGA_TIPO:-shell}
claude_config=${EGEON_CARGA_CLAUDE:-}
[ "$kind" = agente ] && [ -z "$claude_config" ] && { echo "EGEON_CARGA_TIPO=agente pede EGEON_CARGA_CLAUDE" >&2; exit 1; }
ui_pattern="EgeonDeck Next Dev.app/Contents/MacOS/EgeonDeck Next"

cd "$ui"
fvm flutter build macos --profile -t integration_test/load_main.dart

# O grep da linha de comando também casa com o padrão: fica de fora.
running() { ps -axo command= | grep -F "$1" | grep -v grep >/dev/null; }

# O core grava o workbenches.json: só se mexe nele com o dev fechado.
if running "$ui_pattern"; then
  pkill -TERM -f "$ui_pattern" || true
  while running "EgeonDeck Next Dev.app/Contents/MacOS/"; do sleep 0.3; done
fi

mkdir -p "$home/carga-proj"
python3 - "$home" "$count" "$benches" "$kind" "$claude_config" <<'PY'
import json, sys
home, count, benches = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
kind, claude_config = sys.argv[4], sys.argv[5]
extra = ({"type": "agent", "agent": "claude", "model": "haiku",
          "config": claude_config} if kind == "agente" else {"type": "shell"})
ws_path, wb_path = f"{home}/workspaces.json", f"{home}/workbenches.json"
workspaces = json.load(open(ws_path))
project = {"id": "9c1eb2d3", "name": "carga", "path": f"{home}/carga-proj"}
if not any(p["id"] == project["id"] for w in workspaces for p in w.get("projects", [])):
    workspaces[0].setdefault("projects", []).append(project)
json.dump(workspaces, open(ws_path, "w"), indent=2)
cols = 5
nodes = [{"id": f"t{i+1}", **extra, "x": 40 + (i % cols) * 760,
          "y": 40 + (i // cols) * 500, "w": 720, "h": 460} for i in range(count)]
others = [b for b in json.load(open(wb_path)) if not b["id"].startswith("c4a9a00")]
order = max([b.get("tabOrder", 0) for b in others], default=-1) + 1
mine = [{"id": f"c4a9a00{b}", "name": "carga" if b == 0 else f"carga{b+1}",
         "path": project["path"], "project": project["id"], "color": "blue",
         "tabOrder": order + b, "tabActive": True, "nodes": nodes}
        for b in range(benches)]
json.dump(others + mine, open(wb_path, "w"), indent=2)
PY

SKIP_BUILD=1 scripts/make.sh profile dev
rm -f "$home/carga-$label.json" "$home/carga-$label.log"
open -W --env EGEON_CARGA_ROTULO="$label" --env EGEON_CARGA_TIPO="$kind" --env EGEON_CARGA_BANCADAS="$benches" \
  --env EGEON_CARGA_N="$((count * benches))" "build/EgeonDeck Next Dev.app"
cat "$home/carga-$label.json"
