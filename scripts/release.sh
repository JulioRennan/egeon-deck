#!/usr/bin/env bash
# Release do app novo (decisão 52), em dois tempos:
#
#   scripts/release.sh tag X.Y.Z       confere e empurra a tag vX.Y.Z; o GitHub
#                                      Actions compila e cria o rascunho
#   scripts/release.sh publish X.Y.Z   baixa o rascunho, reassina o app do macOS
#                                      com o certificado local, assina cada
#                                      arquivo que o app instala sozinho e publica
#   scripts/release.sh install X.Y.Z   instala a versão publicada do macOS por
#                                      cima de /Applications/EgeonDeck.app
#
# A assinatura acontece aqui, e não no CI, porque a chave das atualizações mora
# só no Keychain desta máquina (scripts/release-key.swift). Cada passo que sai
# da máquina pergunta antes.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"

MODE=${1:-}
VERSION=${2:-}
[[ "$MODE" =~ ^(tag|publish|install)$ && "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] \
  || { echo "uso: scripts/release.sh tag|publish|install X.Y.Z[-alpha.N]"; exit 1; }
TAG="v$VERSION"
# Com sufixo (2.0.0-alpha.1) é pré-release: não vira a "mais recente", e o
# atualizador de quem está na estável não a vê.
PRERELEASE=false
[[ "$VERSION" == *-* ]] && PRERELEASE=true

# Os arquivos que o app troca sozinho levam .sig; o .deb se atualiza à parte.
SIGNED=(
  EgeonDeck-macos-arm64.zip
  EgeonDeck-linux-x86_64.AppImage
)

ask() {
  read -r -p "$1 [s/N] " answer
  [[ "$answer" =~ ^[sS]$ ]] || { echo "parei."; exit 1; }
}

check_versions() {
  local core ui
  core=$(sed -n 's/^version = "\(.*\)"/\1/p' rust/Cargo.toml | head -1)
  ui=$(sed -n 's/^version: \([^+]*\).*/\1/p' ui/pubspec.yaml)
  [ "$core" = "$VERSION" ] || { echo "erro: rust/Cargo.toml está em $core, não $VERSION"; exit 1; }
  [ "$ui" = "$VERSION" ] || { echo "erro: ui/pubspec.yaml está em $ui, não $VERSION"; exit 1; }
  grep -q "^## \[$VERSION\]" CHANGELOG.md \
    || { echo "erro: o CHANGELOG não tem a seção [$VERSION]"; exit 1; }
}

case "$MODE" in
tag)
  check_versions
  git diff --quiet HEAD || { echo "erro: há mudança não commitada"; exit 1; }
  git rev-parse -q --verify "refs/tags/$TAG" >/dev/null && { echo "erro: a tag $TAG já existe"; exit 1; }
  echo "Commit: $(git log -1 --oneline)"
  ask "Criar e empurrar $TAG? O CI compila e cria o rascunho."
  git tag -a "$TAG" -m "$TAG"
  git push origin "$TAG"
  echo "Acompanhe: gh run watch \$(gh run list -w release -L 1 --json databaseId -q '.[0].databaseId')"
  echo "Depois: scripts/release.sh publish $VERSION"
  ;;

publish)
  [ "$(gh release view "$TAG" --json isDraft -q .isDraft)" = "true" ] \
    || { echo "erro: $TAG não é um rascunho (ainda não existe, ou já foi publicada)"; exit 1; }
  swift scripts/release-key.swift public >/dev/null \
    || { echo "erro: sem a chave das atualizações no Keychain"; exit 1; }

  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  gh release download "$TAG" -D "$WORK" -p '*'
  for f in "${SIGNED[@]}"; do
    [ -f "$WORK/$f" ] || { echo "erro: o rascunho não tem $f"; exit 1; }
  done

  # O CI assina o app ad-hoc; o certificado local `egeon-dev` é o que faz o
  # macOS lembrar as permissões entre versões (o mesmo do make.sh).
  SIGN_ID=$(security find-identity -v -p codesigning 2>/dev/null \
            | awk -F'"' '/"egeon-dev"/ { print $2; exit }')
  if [ -n "$SIGN_ID" ]; then
    MAC="$WORK/mac"
    ditto -x -k "$WORK/EgeonDeck-macos-arm64.zip" "$MAC"
    APP=$(find "$MAC" -maxdepth 1 -name '*.app' | head -1)
    # O mesmo do make.sh: o core assina com o identificador do bundle, senão a notificação é recusada.
    BUNDLE_ID=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Contents/Info.plist")
    codesign --force --sign "$SIGN_ID" --identifier "$BUNDLE_ID" "$APP/Contents/MacOS/egeon-app"
    codesign --force --sign "$SIGN_ID" --preserve-metadata=entitlements,flags "$APP"
    rm "$WORK/EgeonDeck-macos-arm64.zip"
    ditto -c -k --keepParent "$APP" "$WORK/EgeonDeck-macos-arm64.zip"
    rm -rf "$MAC"
  else
    echo "aviso: sem o certificado egeon-dev; o app do macOS segue com a assinatura ad-hoc do CI"
  fi

  for f in "${SIGNED[@]}"; do
    swift scripts/release-key.swift sign "$WORK/$f" >/dev/null
  done

  ask "Subir os arquivos assinados e PUBLICAR $TAG?"
  UPLOAD=("$WORK/EgeonDeck-macos-arm64.zip")
  for f in "${SIGNED[@]}"; do UPLOAD+=("$WORK/$f.sig"); done
  gh release upload "$TAG" --clobber "${UPLOAD[@]}"
  if $PRERELEASE; then
    gh release edit "$TAG" --draft=false --prerelease --latest=false
  else
    gh release edit "$TAG" --draft=false --latest
  fi
  gh release view "$TAG" --json url -q .url
  ;;

install)
  APP="/Applications/EgeonDeck.app"
  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  gh release download "$TAG" -D "$WORK" -p EgeonDeck-macos-arm64.zip
  ditto -x -k "$WORK/EgeonDeck-macos-arm64.zip" "$WORK/app"
  codesign --verify --deep "$WORK/app/EgeonDeck.app"
  # Com o app aberto, troca o bundle e deixa o processo de pé: quem roda dentro
  # dele (este terminal, os agentes) não cai. A versão nova vale ao reabrir.
  rm -rf "$APP"
  ditto "$WORK/app/EgeonDeck.app" "$APP"
  # Até a 2.0.0-alpha.7 o app se chamava "EgeonDeck Next".
  rm -rf "/Applications/EgeonDeck Next.app"
  xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
  echo "$TAG instalada em $APP"
  # O grep da linha de comando também casa com o padrão: fica de fora.
  ps -axo command= | grep -F "$APP/Contents/MacOS/" | grep -v grep >/dev/null && echo "o app está aberto: feche com ⌘Q e abra de novo para entrar na versão nova" || true
  ;;
esac
