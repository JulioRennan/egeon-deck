#!/usr/bin/env bash
# Recompila, encerra e sobe de novo — o flavor DEV por padrão, como o dev.sh do
# Swift.
#
#   ui/scripts/dev.sh [debug|profile|release] [dev|stable]
#
# O flavor `feature` é o do feature.sh, que prepara a pasta e chama este.
#
# DART_DEFINES vai para o `flutter build` (flags de teste, como
# DART_DEFINES=--dart-define=EGEON_WEB_LIVE_ZOOM=true).
#
# Dev por padrão de propósito: é ele que se derruba a cada mudança. O estável
# fica de pé com os seus agentes, e é de lá que você pede as mudanças.
set -euo pipefail

UI_DIR=$(cd "$(dirname "$0")/.." && pwd)
cd "$UI_DIR"

CONFIG="${1:-debug}"
FLAVOR="${2:-dev}"

case "$FLAVOR" in
  stable) APP_NAME="EgeonDeck";     HOME_DIR="$HOME/.egeon-next" ;;
  dev)    APP_NAME="EgeonDeck Dev"; HOME_DIR="$HOME/.egeon-next-dev" ;;
  feature) APP_NAME="${FEATURE_APP:?use o feature.sh}"; HOME_DIR="${FEATURE_HOME:?use o feature.sh}" ;;
  *)      echo "flavor desconhecido: $FLAVOR (use dev ou stable)"; exit 1 ;;
esac

APP="$UI_DIR/build/$APP_NAME.app"
# shellcheck source=stop_app.sh
source "$UI_DIR/scripts/stop_app.sh"

# Compilar antes de derrubar: build quebrado com o app já morto te deixa sem
# nada.
# shellcheck disable=SC2086 # DART_DEFINES pode trazer vários --dart-define.
fvm flutter build macos "--$CONFIG" ${DART_DEFINES:-}

stop_app "$APP_NAME"

SKIP_BUILD=1 "$UI_DIR/scripts/make.sh" "$CONFIG" "$FLAVOR"

# Rodado de um terminal do Egeon, o ambiente traz o EGEON_HOME do app em uso, e
# o `open` o repassa ao app: o dev subia na pasta do estável, ligado ao core e
# aos agentes de verdade. Cada flavor acha a sua pasta sozinho.
env -u SKIP_BUILD -u DART_DEFINES -u EGEON_HOME -u EGEON_NODE -u EGEON_TARGET -u EGEON_DECK open -a "$APP"
echo "subiu: $APP"
echo "log:   tail -f $HOME_DIR/egeon.log"
