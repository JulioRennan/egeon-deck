#!/usr/bin/env bash
# Leva o ícone mestre de design/brand/logo para todo lugar que o usa.
# O ícone do app dev do computador não é exportado: o ui/scripts/make.sh o lê
# daqui a cada montagem.
#
#   design/brand/export.sh            exporta
#   design/brand/export.sh --check    só diz se algum destino está desatualizado
#
set -euo pipefail

BRAND="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$BRAND/../.." && pwd)"
MASTER="$BRAND/logo/app-icon.png"
APPICON="$ROOT/ui/macos/Runner/Assets.xcassets/AppIcon.appiconset"
SITE="$ROOT/site/assets"

[[ -f "$MASTER" ]] || { echo "falta o mestre: $MASTER" >&2; exit 1; }
size=$(sips -g pixelWidth "$MASTER" | awk '/pixelWidth/ {print $2}')
height=$(sips -g pixelHeight "$MASTER" | awk '/pixelHeight/ {print $2}')
[[ "$size" == 1024 && "$height" == 1024 ]] || {
  echo "o mestre tem de ser PNG 1024 × 1024 (está ${size} × ${height})" >&2
  exit 1
}

# destino:tamanho
TARGETS=(
  "$APPICON/app_icon_16.png:16"
  "$APPICON/app_icon_32.png:32"
  "$APPICON/app_icon_64.png:64"
  "$APPICON/app_icon_128.png:128"
  "$APPICON/app_icon_256.png:256"
  "$APPICON/app_icon_512.png:512"
  "$APPICON/app_icon_1024.png:1024"
  "$SITE/icon.png:1024"
  "$SITE/icon-256.png:256"
)

# O celular tem um ícone por flavor: `prod` com o do app estável, `dev` com o
# azul. No Android, o legado (mipmap) e a frente do adaptável (drawable).
IOS="$ROOT/mobile/ios/Runner/Assets.xcassets"
ANDROID="$ROOT/mobile/android/app/src"
MOBILE=()
for flavor in prod dev; do
  suffix=""; [[ "$flavor" == dev ]] && suffix="-dev"
  while read -r name px; do
    MOBILE+=("app-icon$suffix.png:824:$IOS/AppIcon$suffix.appiconset/$name:$px")
  done < <(/usr/bin/python3 -I - "$IOS/AppIcon$suffix.appiconset/Contents.json" <<'PY'
import json, sys
seen = {}
for i in json.load(open(sys.argv[1]))["images"]:
    seen[i["filename"]] = round(float(i["size"].split("x")[0]) * int(i["scale"][0]))
print("\n".join(f"{n} {px}" for n, px in seen.items()))
PY
)
  for d in mdpi:48:108 hdpi:72:162 xhdpi:96:216 xxhdpi:144:324 xxxhdpi:192:432; do
    IFS=: read -r density legacy front <<<"$d"
    MOBILE+=("app-icon$suffix.png:824:$ANDROID/$flavor/res/mipmap-$density/ic_launcher.png:$legacy")
    MOBILE+=("app-icon$suffix.png:1236:$ANDROID/$flavor/res/mipmap-$density/ic_launcher_foreground.png:$front")
  done
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

stale=0
place() {
  local tmp="$1" out="$2" px="$3"
  if [[ "$CHECK" == 1 ]]; then
    cmp -s "$tmp" "$out" || { echo "desatualizado: ${out#"$ROOT"/}"; stale=1; }
  else
    mkdir -p "$(dirname "$out")"
    cp "$tmp" "$out"
    echo "ok  ${out#"$ROOT"/} ($px)"
  fi
}
CHECK=0; [[ "${1:-}" == "--check" ]] && CHECK=1

for t in "${TARGETS[@]}"; do
  out="${t%:*}"
  px="${t##*:}"
  tmp="$WORK/$(basename "$out")-$px.png"
  # Em 1024 o mestre vai como está: redimensionar reencoda e muda os bytes.
  if [[ "$px" == 1024 ]]; then
    cp "$MASTER" "$tmp"
  else
    sips -z "$px" "$px" "$MASTER" --out "$tmp" >/dev/null
  fi
  place "$tmp" "$out" "$px"
done

swiftc -O "$BRAND/mobile_icon.swift" -o "$WORK/mobile_icon"
for m in "${MOBILE[@]}"; do
  IFS=: read -r master frame out px <<<"$m"
  "$WORK/mobile_icon" "$BRAND/logo/$master" "$WORK/mobile.png" "$px" "$frame"
  place "$WORK/mobile.png" "$out" "$px"
done

exit "$stale"
