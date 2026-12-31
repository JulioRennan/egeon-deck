#!/usr/bin/env bash
# Um Egeon de dev só para uma feature, ao lado dos outros: app, ícone,
# identificador e pasta de dados próprios. Nasce com a tarefa e some com ela.
#
#   ui/scripts/feature.sh up <nome> [ETIQUETA] [#cor]   compila e abre (ou reabre)
#   ui/scripts/feature.sh down <nome>                   fecha e apaga app e dados
#   ui/scripts/feature.sh list                          as que existem
#
# <nome>: minúsculas, números e hífen (até 20). ETIQUETA: até 8 caracteres, o
# que se lê no Dock; sem ela, a primeira palavra do nome. Sem cor, a primeira
# livre. Ao reabrir, etiqueta e cor continuam as mesmas.
set -euo pipefail

UI_DIR=$(cd "$(dirname "$0")/.." && pwd)
ROOT=$(cd "$UI_DIR/.." && pwd)
# O azul é do dev e o branco e preto do estável: ficam fora.
COLORS="#2E7D4F #B3621B #7A4BA8 #1D7F86 #A83E74 #7A6A1E #984340 #55606E"
# A marca de que a pasta é nossa: sem ela o `down` não apaga nada.
MARK="feature.txt"

fail() { echo "erro: $*" >&2; exit 1; }
field() { sed -n "s/^$2=//p" "$1/$MARK" | head -1; }

list() {
  local dir found=0 state
  for dir in "$HOME"/.egeon-feature-*; do
    [ -f "$dir/$MARK" ] || continue
    found=1
    state=fechado
    pgrep -f "/$(field "$dir" app).app/Contents/MacOS/" >/dev/null && state=aberto
    echo "${dir##*/.egeon-feature-}  $(field "$dir" label)  $(field "$dir" color)  $state  $(field "$dir" root)"
  done
  [ "$found" = 1 ] || echo "nenhum dev de feature"
}

setup() {
  case "$NAME" in
    ''|-*|*-|*[!a-z0-9-]*) fail "nome inválido: '$NAME' (minúsculas, números e hífen)" ;;
    dev|stable|next) fail "'$NAME' é de outro flavor" ;;
  esac
  [ ${#NAME} -le 20 ] || fail "nome com mais de 20 caracteres"
  FEATURE_NAME="$NAME"
  FEATURE_HOME="$HOME/.egeon-feature-$NAME"
  FEATURE_APP="EgeonDeck $(echo "$NAME" | tr - ' ' | awk '{ print toupper(substr($0,1,1)) substr($0,2) }')"
}

free_color() {
  local used="" dir color
  for dir in "$HOME"/.egeon-feature-*; do
    [ -f "$dir/$MARK" ] && used="$used $(field "$dir" color)"
  done
  for color in $COLORS; do
    case "$used" in *"$color"*) ;; *) echo "$color"; return ;; esac
  done
  echo "${COLORS%% *}"
}

# A pasta nasce com os componentes, templates e CLIs do dev e com a worktree já
# como projeto. As bancadas não vêm: dois apps retomariam a mesma conversa.
seed() {
  local file
  mkdir -p "$FEATURE_HOME"
  for file in agents.json components.json templates.json; do
    [ -f "$HOME/.egeon-next-dev/$file" ] && cp "$HOME/.egeon-next-dev/$file" "$FEATURE_HOME/$file"
  done
  # A limpeza de órfãos marca os processos de todo dev do mesmo jeito: ligada,
  # uma feature encerraria os da outra.
  echo '{"enabled": false}' > "$FEATURE_HOME/processes.json"
  python3 -I - "$FEATURE_HOME/workspaces.json" "$LABEL" "$ROOT" <<'PY'
import json, os, secrets, sys
out, label, root = sys.argv[1:]
project = {"id": secrets.token_hex(4), "name": os.path.basename(root), "path": root}
json.dump([{"id": secrets.token_hex(4), "name": label, "projects": [project]}],
          open(out, "w"), ensure_ascii=False, indent=2)
PY
}

# O binário do Claude não traz mais a tabela de modelos: esforço e janela de
# contexto só se herdam do catálogo que já está na pasta. Sem ele, o dev mostra
# "sem esforço" e o contexto sem número.
seed_models() {
  local from="$HOME/.egeon-next-dev/claude-models.json" to="$FEATURE_HOME/claude-models.json"
  grep -q '"defaultEffort"' "$from" 2>/dev/null || return 0
  grep -q '"defaultEffort"' "$to" 2>/dev/null || cp "$from" "$to"
}

# Sem a pasta da voz, o chat e o Duo não mostram nem o ditado nem a conversa. O
# `-c` clona no APFS: são gigas que não ocupam disco de novo.
seed_voice() {
  local from
  [ -e "$FEATURE_HOME/voice" ] && return 0
  for from in "$HOME/.egeon-voz/voice" "$HOME/.egeon-next-dev/voice"; do
    [ -f "$from/speaker.py" ] || continue
    cp -Rc "$from" "$FEATURE_HOME/voice" || echo "aviso: a voz não foi copiada; o dev abre sem ela" >&2
    return 0
  done
}

up() {
  setup
  local old_root
  if [ -f "$FEATURE_HOME/$MARK" ]; then
    old_root=$(field "$FEATURE_HOME" root)
    [ "$old_root" = "$ROOT" ] || [ ! -d "$old_root" ] || fail "'$NAME' já é da worktree $old_root"
    LABEL="${LABEL:-$(field "$FEATURE_HOME" label)}"
    COLOR="${COLOR:-$(field "$FEATURE_HOME" color)}"
  elif [ -e "$FEATURE_HOME" ]; then
    fail "$FEATURE_HOME existe e não foi criada por este script"
  fi
  LABEL=$(printf '%s' "${LABEL:-${NAME%%-*}}" | tr '[:lower:]' '[:upper:]')
  COLOR="${COLOR:-$(free_color)}"
  [ ${#LABEL} -le 8 ] || fail "etiqueta com mais de 8 caracteres: $LABEL (passe uma menor)"
  echo "$COLOR" | grep -qE '^#[0-9A-Fa-f]{6}$' || fail "cor inválida: $COLOR (use #RRGGBB)"

  [ -d "$FEATURE_HOME" ] || seed
  seed_models
  seed_voice
  printf 'app=%s\nlabel=%s\ncolor=%s\nroot=%s\n' "$FEATURE_APP" "$LABEL" "$COLOR" "$ROOT" > "$FEATURE_HOME/$MARK"
  FEATURE_ICON="$FEATURE_HOME/icon.png"
  swift "$UI_DIR/scripts/feature_icon.swift" "$ROOT/design/brand/logo/app-icon-dev.png" \
    "$FEATURE_ICON" "$COLOR" "$LABEL"

  export FEATURE_NAME FEATURE_HOME FEATURE_APP FEATURE_ICON
  "$UI_DIR/scripts/dev.sh" "${CONFIG:-debug}" feature
}

down() {
  setup
  [ -f "$FEATURE_HOME/$MARK" ] || fail "não há dev de feature '$NAME' (veja: feature.sh list)"
  local app id
  app="$(field "$FEATURE_HOME" root)/ui/build/$FEATURE_APP.app"
  id="dev.duckcoder.egeondeck.feature.$NAME"
  # shellcheck source=stop_app.sh
  source "$UI_DIR/scripts/stop_app.sh"
  stop_app "$FEATURE_APP"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$app" >/dev/null 2>&1 || true
  rm -rf "$app" "$FEATURE_HOME"
  defaults delete "$id" >/dev/null 2>&1 || true
  rm -rf "$HOME/Library/Caches/$id" "$HOME/Library/WebKit/$id" "$HOME/Library/HTTPStorages/$id" \
    "$HOME/Library/Preferences/$id.plist" "$HOME/Library/Saved Application State/$id.savedState"
  echo "apagado: $FEATURE_APP (a worktree e a branch ficam)"
}

CMD="${1:-}"; NAME="${2:-}"; LABEL="${3:-}"; COLOR="${4:-}"
case "$CMD" in
  up) up ;;
  down) down ;;
  list) list ;;
  *) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
