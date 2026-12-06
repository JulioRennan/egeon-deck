#!/usr/bin/env bash
# Monta as bancadas de demonstração do site e sobe o app dev em cima delas.
#
#   scripts/site/demo.sh [reset]
#
# Tudo mora em /Users/Shared/egeon-demo: os projetos de exemplo e o EGEON_HOME
# próprio. Pasta compartilhada de propósito: o caminho aparece no terminal e no
# chat, e não carrega o nome de usuário de ninguém. O app dev já compilado
# (ui/scripts/make.sh profile dev) sobe com esse EGEON_HOME, então nunca encosta
# em ~/.egeon, ~/.egeon-next nem ~/.egeon-next-dev.
#
# `reset` apaga a demo e recomeça do zero (projetos, conversas, trilha).
# CLAUDE_CONFIG (padrão ~/.claude) é a pasta do Claude Code que os agentes usam.
set -euo pipefail

ROOT=/Users/Shared/egeon-demo
HOME_DIR="$ROOT/home"
PROJ="$ROOT/projetos"
UI_DIR=$(cd "$(dirname "$0")/../../ui" && pwd)
APP="$UI_DIR/build/EgeonDeck Next Dev.app"
CLAUDE_CONFIG=${CLAUDE_CONFIG:-$HOME/.claude}
BIN="$APP/Contents/MacOS/EgeonDeck Next"
CORE="$APP/Contents/MacOS/egeon-app"

[ -d "$APP" ] || { echo "erro: $APP não existe (rode ui/scripts/make.sh profile dev)"; exit 1; }

# Só o app desta demo, a janela e o core (que grava o workbenches.json ao sair,
# e escreveria depois do reset): o mesmo bundle pode estar aberto como o dev de quem
# trabalha (~/.egeon-next-dev), e esse não é para fechar. `ps eww -p` mostra o
# ambiente do processo, onde está o EGEON_HOME com que ele subiu.
demo_pids() {
  local pid
  for pid in $(pgrep -f "$APP/Contents/MacOS/" || true); do
    case "$(ps -o comm= -p "$pid")" in "$BIN" | "$CORE") ;; *) continue ;; esac
    ps eww -p "$pid" | grep -qF "EGEON_HOME=$HOME_DIR" && echo "$pid"
  done
  return 0
}

# O core grava o workbenches.json ao sair: com a demo aberta, o que se escreve
# aqui seria sobrescrito.
pids=$(demo_pids)
if [ -n "$pids" ]; then
  # shellcheck disable=SC2086 # um pid por palavra.
  kill -TERM $pids 2>/dev/null || true
  for _ in $(seq 1 60); do [ -z "$(demo_pids)" ] && break; sleep 0.3; done
  [ -z "$(demo_pids)" ] || { echo "erro: o app da demo não fechou em 20 s"; exit 1; }
fi

[ "${1:-}" = reset ] && rm -rf "$ROOT"
mkdir -p "$HOME_DIR" "$PROJ"

seed() {
  local dir="$PROJ/$1"
  [ -d "$dir/.git" ] && return
  mkdir -p "$dir"
  (cd "$dir" && eval "$2" && git init -q -b main && git add -A \
    && git -c user.name=demo -c user.email=demo@egeon.local commit -qm "início")
}

seed loja '
mkdir -p web/src api/src
printf ".omc/\n" > .gitignore
cat > README.md <<EOF
# Loja

Vitrine em React (web/) e API de pedidos em Node (api/).
EOF
cat > web/src/produtos.ts <<EOF
export type Produto = { id: number; nome: string; preco: number; categoria: string };

export const produtos: Produto[] = [
  { id: 1, nome: "Caneca esmaltada", preco: 59.9, categoria: "cozinha" },
  { id: 2, nome: "Luminária de mesa", preco: 189, categoria: "casa" },
  { id: 3, nome: "Caderno pontilhado", preco: 42.5, categoria: "papelaria" },
  { id: 4, nome: "Prensa francesa", preco: 149, categoria: "cozinha" },
];
EOF
cat > web/src/Vitrine.tsx <<EOF
import { produtos } from "./produtos";

export function Vitrine() {
  return (
    <ul className="vitrine">
      {produtos.map((p) => (
        <li key={p.id}>
          {p.nome} <b>R$ {p.preco.toFixed(2)}</b>
        </li>
      ))}
    </ul>
  );
}
EOF
cat > api/src/rotas.ts <<EOF
import { createServer } from "node:http";

const pedidos: { id: number; itens: number[] }[] = [];

export const servidor = createServer((req, res) => {
  if (req.method === "GET" && req.url === "/pedidos") {
    res.end(JSON.stringify(pedidos));
    return;
  }
  res.statusCode = 404;
  res.end();
});
EOF
cat > package.json <<EOF
{ "name": "loja", "private": true, "type": "module", "scripts": { "test": "node --test" } }
EOF
'

seed blog '
mkdir -p posts
cat > README.md <<EOF
# Blog

Posts em Markdown, publicados por um script de build.
EOF
cat > posts/2026-11-20-bancadas.md <<EOF
# Uma bancada por frente

Rascunho.
EOF
cat > build.sh <<EOF
#!/bin/sh
ls posts
EOF
chmod +x build.sh
'

seed pagamentos '
mkdir -p src
cat > README.md <<EOF
# Pagamentos

Serviço que concilia os pagamentos do dia.
EOF
cat > src/conciliar.py <<EOF
def conciliar(pagamentos, extrato):
    return [p for p in pagamentos if p not in extrato]
EOF
'

python3 - "$HOME_DIR" "$PROJ" "$CLAUDE_CONFIG" <<'PY'
import json, os, sys

home, proj, claude = sys.argv[1], sys.argv[2], sys.argv[3]

# O canvas enquadra a partir da origem do documento: a margem tira os cards de
# baixo do trilho e da barra de ações.
MX, MY = 140, 170

def agent(id, x, y, w=620, h=430, model="sonnet", effort=None, prompt=None, maestro=False):
    node = {"type": "agent", "id": id, "agent": "claude", "config": claude,
            "model": model, "x": x + MX, "y": y + MY, "w": w, "h": h}
    if effort: node["effort"] = effort
    if prompt: node["prompt"] = prompt
    if maestro: node["maestro"] = True
    return node

def shell(id, x, y, w=560, h=300, cwd=None):
    node = {"type": "shell", "id": id, "x": x + MX, "y": y + MY, "w": w, "h": h}
    if cwd: node["cwd"] = cwd
    return node

projects = [
    {"id": "d3e0a001", "name": "loja", "path": f"{proj}/loja"},
    {"id": "d3e0a002", "name": "blog", "path": f"{proj}/blog"},
    {"id": "d3e0a003", "name": "pagamentos", "path": f"{proj}/pagamentos"},
]
workspaces = [{"id": "d3e0f001", "name": "Estúdio", "projects": projects,
               "lastConfigs": {"claude": claude}}]

loja = {
    "id": "d3e0b001", "name": "loja", "path": f"{proj}/loja", "project": "d3e0a001",
    "color": "blue", "tabOrder": 0, "tabActive": True, "view": "canvas",
    "rules": "Não commite sem me perguntar. Respostas curtas, em português.",
    "nodes": [
        agent("maestro", 0, 0, 620, 900, model="opus", maestro=True,
              prompt="Você é o maestro da bancada loja: divide o trabalho entre front, back e revisor."),
        agent("front", 660, 0, prompt="Você cuida da vitrine em React, em web/."),
        agent("back", 660, 470, prompt="Você cuida da API de pedidos, em api/."),
        agent("revisor", 1320, 0, 620, 900, model="opus", effort="high",
              prompt="Você revisa o diff de front e back antes de qualquer commit."),
    ],
    "edges": [
        {"from": "front", "to": "revisor"}, {"from": "revisor", "to": "front"},
        {"from": "back", "to": "revisor"}, {"from": "revisor", "to": "back"},
    ],
}
blog = {
    "id": "d3e0b002", "name": "blog", "path": f"{proj}/blog", "project": "d3e0a002",
    "color": "teal", "tabOrder": 1, "view": "canvas",
    "nodes": [
        agent("redator", 0, 0, model="sonnet", prompt="Você escreve os posts do blog."),
        shell("build", 660, 0),
    ],
}
pagamentos = {
    "id": "d3e0b003", "name": "pagamentos", "path": f"{proj}/pagamentos", "project": "d3e0a003",
    "color": "amber", "tabOrder": 2, "view": "canvas",
    "nodes": [agent("claude", 0, 0, model="haiku")],
}
vitrine = {
    "id": "d3e0b004", "name": "vitrine", "path": f"{proj}/loja", "project": "d3e0a001",
    "color": "pink", "view": "canvas",
    "nodes": [agent("maestro", 0, 0, 640, 560, model="opus", maestro=True)],
}

json.dump(workspaces, open(f"{home}/workspaces.json", "w"), indent=2, ensure_ascii=False)
path = f"{home}/workbenches.json"
if not os.path.exists(path):
    json.dump([loja, blog, pagamentos, vitrine], open(path, "w"), indent=2, ensure_ascii=False)
PY

# O OMC (plugin do Claude Code de quem grava) pesa os ganchos e escreve na
# tela dos agentes: na demo ele fica desligado pelo ambiente do perfil. O
# agents.json nasce no primeiro arranque do core, que sobe sozinho, sem janela.
if [ ! -f "$HOME_DIR/agents.json" ]; then
  env -u EGEON_NODE -u EGEON_TARGET -u EGEON_DECK -u EGEON_FLAVOR \
    EGEON_HOME="$HOME_DIR" "$APP/Contents/MacOS/egeon-app" >/dev/null 2>&1 &
  core=$!
  for _ in $(seq 1 50); do [ -f "$HOME_DIR/agents.json" ] && break; sleep 0.2; done
  kill -TERM "$core" 2>/dev/null || true
  wait "$core" 2>/dev/null || true
fi
python3 - "$HOME_DIR/agents.json" <<'PY2'
import json, sys
path = sys.argv[1]
agents = json.load(open(path))
agents["claude"].setdefault("env", {})["DISABLE_OMC"] = "1"
json.dump(agents, open(path, "w"), indent=2, ensure_ascii=False)
PY2

# Rodado de um terminal do próprio Egeon, o ambiente traz o endereço e a pasta
# do app em uso; o `open` os repassaria à demo.
env -u EGEON_NODE -u EGEON_TARGET -u EGEON_DECK -u EGEON_FLAVOR \
  open -n --env EGEON_HOME="$HOME_DIR" "$APP"
echo "subiu: $APP"
echo "socket: $HOME_DIR/sock"
echo "log:    tail -f $HOME_DIR/egeon.log"
