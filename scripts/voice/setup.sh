#!/usr/bin/env bash
# Instala o modo voz (docs/05-voz.md) no Egeon Deck Voz: a fala (Pokka,
# 500 MB), a escuta (Parakeet v3, 640 MB, e o Silero VAD) e as dependências.
#
#   scripts/voice/setup.sh [pasta com o modelo da fala já baixado]
#
# VOICE_DIR muda o destino (padrão: ~/.egeon-voz/voice).
#
# Só em Mac com Apple Silicon. Rodar de novo atualiza o speaker.py e baixa só
# o que faltar.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
VOICE="${VOICE_DIR:-$HOME/.egeon-voz/voice}"
# Fixo: a voz aprovada foi a desta versão.
MODEL_COMMIT="1d01f1defb43f71f35869675f0dd00be3a366ed1"

[[ "$(uname -sm)" == "Darwin arm64" ]] || { echo "só em Mac com Apple Silicon"; exit 1; }
command -v uv >/dev/null || { echo "falta o uv: brew install uv"; exit 1; }

mkdir -p "$VOICE"
[[ -d "$VOICE/.venv" ]] || uv venv -q "$VOICE/.venv" --python 3.12
uv pip install -q --python "$VOICE/.venv/bin/python" \
  pokka-tts==1.2.0 numpy==2.2.6 sounddevice==0.5.2 sherpa-onnx==2.0.4 livekit==1.4.0

if [[ ! -s "$VOICE/pokka/model.safetensors" ]]; then
  if [[ -n "${1:-}" && -s "$1/model.safetensors" ]]; then
    cp -RLc "$1" "$VOICE/pokka"
  else
    # Pasta provisória: um download cortado não passa por pronto.
    "$VOICE/.venv/bin/python" -I - "$VOICE/pokka.part" "$MODEL_COMMIT" <<'PY'
import sys
from huggingface_hub import snapshot_download
snapshot_download("bgub/pokka", revision=sys.argv[2], allow_patterns="pokka-q8/*", local_dir=sys.argv[1])
PY
    mv "$VOICE/pokka.part/pokka-q8" "$VOICE/pokka"
    rm -rf "$VOICE/pokka.part"
  fi
fi

STT="$VOICE/stt"
RELEASES="https://github.com/k2-fsa/sherpa-onnx/releases/download/asr-models"
PARAKEET="sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8"
mkdir -p "$STT"
if [[ ! -s "$STT/tokens.txt" ]]; then
  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  curl -fL "$RELEASES/$PARAKEET.tar.bz2" | tar -xj -C "$WORK"
  cp "$WORK/$PARAKEET"/{encoder,decoder,joiner}.int8.onnx "$STT/"
  cp "$WORK/$PARAKEET/tokens.txt" "$STT/"
fi
[[ -s "$STT/silero_vad.onnx" ]] || curl -fL "$RELEASES/silero_vad.onnx" -o "$STT/silero_vad.onnx"

# Por último: é por ele que o app sabe que a voz está pronta.
mkdir -p "$VOICE/voices"
cp "$HERE"/voices/* "$VOICE/voices/"
cp "$HERE/speaker.py" "$VOICE/speaker.py"
echo "voz instalada em $VOICE"
