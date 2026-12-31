# Leva a voz para a pasta de dados de um app. Para dar `source`, não rodar.
#
# Ela mora fora do bundle, são gigas de modelos: instalar o app não a leva, e
# sem a pasta o chat e o Duo não mostram nem o ditado nem a conversa.

# seed_voice <pasta de dados> <raiz do repositório>
seed_voice() {
  local to="$1/voice" kit="$2/scripts/voice" from part item
  if [ ! -f "$to/speaker.py" ]; then
    for from in "$HOME/.egeon-voz/voice" "$HOME/.egeon-next/voice"; do
      [ "$from" != "$to" ] && [ -f "$from/speaker.py" ] && [ -d "$from/pokka" ] || continue
      # Pasta provisória: uma cópia cortada não passa por pronta. O `-c` clona no
      # APFS, sem ocupar disco de novo.
      part="$to.part"
      rm -rf "$part"
      mkdir -p "$part"
      for item in .venv pokka stt voices NOTICE speaker.py; do
        [ ! -e "$from/$item" ] || cp -Rc "$from/$item" "$part/" || { rm -rf "$part"; break 2; }
      done
      [ ! -e "$to" ] || mv "$to" "$to.incompleta-$(date +%s)"
      mv "$part" "$to"
      break
    done
  fi
  if [ ! -f "$to/speaker.py" ]; then
    echo "AVISO: o app fica SEM VOZ. Para pôr: VOICE_DIR=\"$to\" scripts/voice/setup.sh" >&2
    return 0
  fi
  # O motor é do repositório e tem de ser o da versão que está entrando.
  cp "$kit/speaker.py" "$to/speaker.py"
  mkdir -p "$to/voices"
  cp "$kit"/voices/* "$to/voices/"
  echo "voz em $to"
}
