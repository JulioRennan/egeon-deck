# Encerra um app já aberto pelo nome do bundle. Para dar `source`, não rodar.

# stop_app <nome do bundle, sem .app>
stop_app() {
  # O caminho do bundle distingue os processos: o executável tem o mesmo nome
  # em todos os flavors.
  local ui="/$1.app/Contents/MacOS/EgeonDeck" core="/$1.app/Contents/MacOS/egeon-app"
  pgrep -f "$ui" >/dev/null || pgrep -f "$core" >/dev/null || return 0
  # A UI não guarda estado: quem grava o workbenches.json é o core, que sai
  # sozinho e em ordem quando o cano do stdin fecha com a morte da UI. Por isso
  # SIGTERM basta, sem o `osascript … quit` que o Swift precisava.
  pkill -TERM -f "$ui" || true
  for _ in $(seq 1 50); do
    pgrep -f "$ui" >/dev/null || pgrep -f "$core" >/dev/null || break
    sleep 0.2
  done
  if pgrep -f "$core" >/dev/null; then
    echo "aviso: o core não saiu em 10 s; mandando SIGTERM a ele"
    pkill -TERM -f "$core" || true
    while pgrep -f "$core" >/dev/null; do sleep 0.2; done
  fi
  echo "app anterior encerrado ($1)"
}
