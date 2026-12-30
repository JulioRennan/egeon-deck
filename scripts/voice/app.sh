#!/usr/bin/env bash
# Gera e abre o "Egeon Deck Voz": o app de dev já compilado, com nome, ícone,
# identificador e pasta (~/.egeon-voz) próprios, para validar a voz ao lado dos
# outros Egeons. Compile antes com `fvm flutter build macos --debug`.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SRC="$ROOT/ui/build/macos/Build/Products/Debug/EgeonDeck.app"
APP="$ROOT/ui/build/Egeon Deck Voz.app"
VOZ_HOME="$HOME/.egeon-voz"
ID="dev.duckcoder.egeondeck.voz"
SIGN_ID="${EG_SIGN_ID:-egeon-dev}"

[[ -d "$SRC" ]] || { echo "compile antes: cd ui && fvm flutter build macos --debug"; exit 1; }
[[ -f "$VOZ_HOME/voice/speaker.py" ]] || { echo "falta a voz em $VOZ_HOME/voice (scripts/voice/setup.sh)"; exit 1; }
if pgrep -f "/Egeon Deck Voz.app/Contents/MacOS/" >/dev/null; then
  echo "o Egeon Deck Voz está aberto: feche-o antes"; exit 1
fi
mkdir -p "$VOZ_HOME/voice/voices"
cp "$ROOT"/scripts/voice/voices/* "$VOZ_HOME/voice/voices/"
cp "$ROOT/scripts/voice/speaker.py" "$VOZ_HOME/voice/speaker.py"

rm -rf "$APP"
ditto "$SRC" "$APP"
PLIST="$APP/Contents/Info.plist"
pb() { /usr/libexec/PlistBuddy -c "$1" "$PLIST"; }
pb "Set :CFBundleIdentifier $ID"
pb "Set :CFBundleName Egeon Deck Voz"
pb "Delete :CFBundleDisplayName" 2>/dev/null || true
pb "Add :CFBundleDisplayName string Egeon Deck Voz"
pb "Delete :LSEnvironment" 2>/dev/null || true
pb "Add :LSEnvironment dict"
pb "Add :LSEnvironment:EGEON_FLAVOR string dev"
# No plist, e não no `open`: vale também para quem abre pelo Finder ou Dock.
pb "Add :LSEnvironment:EGEON_HOME string $VOZ_HOME"
pb "Delete :CFBundleIconName" 2>/dev/null || true
pb "Delete :CFBundleIconFile" 2>/dev/null || true
pb "Add :CFBundleIconFile string AppIconVoz"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
SET="$WORK/AppIcon.iconset"
mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$ROOT/scripts/voice/app-icon-voz.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$ROOT/scripts/voice/app-icon-voz.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o "$APP/Contents/Resources/AppIconVoz.icns"

sign() { codesign --force --sign "$1" --identifier "$ID" "$APP/Contents/MacOS/egeon-app" 2>/dev/null \
  && codesign --force --sign "$1" --preserve-metadata=entitlements,flags "$APP" 2>/dev/null; }
sign "$SIGN_ID" || sign - || { echo "erro: codesign falhou"; exit 1; }
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" || true

# Aberto de um terminal do Egeon, o app não pode herdar o endereço dele.
env -u EGEON_HOME -u EGEON_NODE -u EGEON_TARGET -u EGEON_DECK open "$APP"
echo "abriu: $APP"
