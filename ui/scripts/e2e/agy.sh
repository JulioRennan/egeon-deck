#!/bin/bash
# Ponta a ponta da tela do nó Antigravity (integration_test/agy_e2e_test.dart):
# o app de verdade, o egeon-app de verdade e o `agy` de verdade. ABRE A JANELA
# na tela de quem roda e GASTA tokens da conta do agy.
# O core e o agy rodam com HOME temporário (o plugin `egeon` não vai ao
# ~/.gemini real) e EGEON_HOME temporário; nunca ~/.egeon nem ~/.egeon-next.
#   scripts/e2e/agy.sh <caminho do egeon-app>
# Capturas: <pasta>/shots/*.png (pasta: EGEON_E2E_HOME, padrão /tmp/egagy).
set -euo pipefail
core=$(readlink -f "${1:?caminho do egeon-app}")
home=$(realpath -m "${EGEON_E2E_HOME:-/tmp/egagy}")
case "$home" in /tmp/?*) ;; *) echo "EGEON_E2E_HOME fora de /tmp: recuso" >&2; exit 1 ;; esac
ui=$(cd "$(dirname "$0")/../.." && pwd)
rm -rf "$home"
mkdir -p "$home/egeon" "$home/home" "$home/proj" "$home/shots"
# O agy lê o login do sistema, não do HOME: só o plugin e o cache ficam aqui.
cat >"$home/core.sh" <<SH
#!/bin/bash
export HOME="$home/home"
exec "$core" "\$@"
SH
chmod +x "$home/core.sh"
python3 - "$home" <<'PY'
import json, sys
home = sys.argv[1]
json.dump([{"id": "d2368a20", "name": "Geral", "projects": [
    {"id": "9c1eb2d3", "name": "e2e", "path": f"{home}/proj"}]}],
    open(f"{home}/egeon/workspaces.json", "w"), indent=2)
json.dump([{"id": "a9a00001", "name": "e2e", "path": f"{home}/proj",
            "project": "9c1eb2d3", "color": "blue", "tabOrder": 0,
            "tabActive": True,
            "nodes": [{"id": "agy", "type": "agent", "agent": "antigravity",
                       "x": 40, "y": 40, "w": 900, "h": 560}]}],
          open(f"{home}/egeon/workbenches.json", "w"), indent=2)
PY
cd "$ui"
EGEON_HOME="$home/egeon" EGEON_APP_BIN="$home/core.sh" EGEON_E2E_HOME="$home" \
  fvm flutter test integration_test/agy_e2e_test.dart -d linux
