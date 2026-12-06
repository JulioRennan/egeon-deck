#!/usr/bin/env bash
# Confere o site e as apresentações antes de publicar: toda referência local
# aponta para um arquivo que existe, e o texto não fala do que saiu do produto
# (o navegador no canvas e o app Swift).
#
#   scripts/site/check.sh
set -euo pipefail
cd "$(dirname "$0")/../../site"

python3 - <<'PY'
import html.parser, pathlib, re, sys, urllib.parse

BANIDAS = re.compile(r"navegador|webview|web view|swift|appkit|swiftterm|EgeonDeck\.zip", re.I)
erros = []

class Refs(html.parser.HTMLParser):
    def __init__(self):
        super().__init__()
        self.refs, self.text, self.skip = [], [], 0
    def handle_starttag(self, tag, attrs):
        if tag in ("script", "style"):
            self.skip += 1
        for name, value in attrs:
            if name in ("src", "href", "poster") and value:
                self.refs.append(value)
            if name in ("alt", "title", "content", "aria-label") and value:
                self.text.append(value)
    def handle_endtag(self, tag):
        if tag in ("script", "style"):
            self.skip -= 1
    def handle_data(self, data):
        if not self.skip:
            self.text.append(data)

paginas = sorted(pathlib.Path(".").rglob("*.html"))
if not paginas:
    erros.append("nenhuma página em site/")
for pagina in paginas:
    parser = Refs()
    parser.feed(pagina.read_text(encoding="utf-8"))
    for ref in parser.refs:
        if re.match(r"^(https?:|mailto:|data:|#)", ref):
            continue
        alvo = (pagina.parent / urllib.parse.unquote(ref.split("#")[0].split("?")[0])).resolve()
        if not alvo.exists():
            erros.append(f"{pagina}: referência quebrada {ref}")
    texto = " ".join(parser.text)
    for achado in sorted(set(m.group(0).lower() for m in BANIDAS.finditer(texto))):
        erros.append(f"{pagina}: cita '{achado}'")

for css in pathlib.Path(".").rglob("*.css"):
    for ref in re.findall(r"url\(['\"]?([^'\")]+)", css.read_text(encoding="utf-8")):
        if ref.startswith(("data:", "http")):
            continue
        if not (css.parent / ref).resolve().exists():
            erros.append(f"{css}: url quebrada {ref}")

if erros:
    print("\n".join(erros))
    sys.exit(1)
PY
