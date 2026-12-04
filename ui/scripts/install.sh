#!/usr/bin/env bash
# Compila o estável e instala por cima de /Applications/EgeonDeck Next.app,
# fechando e reabrindo o app que estiver rodando para já entrar na versão nova.
#
#   ui/scripts/install.sh            compila (release) e instala
#   SKIP_BUILD=1 ui/scripts/install.sh   instala o que já está em ui/build
#
# Rodado de dentro do próprio app (um agente no terminal dele), fechar o app
# mata quem chamou: o fechar-e-reabrir roda numa sessão própria, solta do
# terminal, e sobrevive ao fim dele.
set -euo pipefail

UI_DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$UI_DIR"

APP="/Applications/EgeonDeck Next.app"
BUNDLE_ID="dev.duckcoder.egeondeck.next"
BUILT="build/EgeonDeck Next.app"

# O terminal de um agente carrega as variáveis do app em que roda; o build e o
# app reaberto não podem herdá-las.
unset EGEON_HOME EGEON_NODE EGEON_TARGET EGEON_DECK

if [ "${SKIP_BUILD:-}" != "1" ]; then
  scripts/make.sh release stable
fi
codesign --verify --deep "$BUILT"

# Trocar o bundle com o app aberto não derruba o processo: ele segue na versão
# antiga até reabrir.
rm -rf "$APP"
ditto "$BUILT" "$APP"
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
echo "instalado em $APP"

# O grep da linha de comando também casa com o padrão: fica de fora.
if ! ps -axo command= | grep -F "$APP/Contents/MacOS/" | grep -v grep >/dev/null; then
  echo "o app não estava aberto"
  exit 0
fi

echo "fechando e reabrindo o app em ${RESTART_DELAY:-2}s"
# setsid pelo perl (o macOS não tem o comando): sessão nova, sem o terminal
# que vai morrer junto com o app.
perl -MPOSIX -e 'POSIX::setsid(); exec @ARGV' bash -c '
  app=$1; id=$2
  sleep "$3"
  osascript -e "tell application id \"$id\" to quit" >/dev/null 2>&1 || true
  for _ in $(seq 60); do
    ps -axo command= | grep -F "$app/Contents/MacOS/" | grep -v grep >/dev/null || break
    sleep 0.5
  done
  pkill -TERM -f "$app/Contents/MacOS/" 2>/dev/null || true
  sleep 1
  open "$app"
' _ "$APP" "$BUNDLE_ID" "${RESTART_DELAY:-2}" </dev/null >/dev/null 2>&1 &
disown || true
