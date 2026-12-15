#!/usr/bin/env python3
"""Gera os ícones de arquivo e pasta do app (decisão 97) a partir da extensão
Material Icon Theme do VS Code (MIT), publicada no npm como `material-icon-theme`.

Uso, de ui/:
    python3 third_party/material-icon-theme/generate.py            # versão de VERSION
    python3 third_party/material-icon-theme/generate.py 5.42.0     # atualiza
    python3 third_party/material-icon-theme/generate.py --tgz pacote.tgz

Lê o `dist/material-icons.json` que a própria extensão gera (o tema do VS
Code) e grava:
  assets/file_icons/icons/<nome>.svg   um SVG por ícone do tema escuro
  assets/file_icons/manifest.json      o mapa enxuto que a UI lê ao abrir
e atualiza VERSION e LICENSE aqui. Nada de Dart gerado: a UI só lê o JSON.

O app é sempre escuro: as variantes `_light` e o `highContrast` ficam de fora.
Os `languageIds` também: o VS Code os usa pela linguagem que ele reconhece no
arquivo, e as extensões de cada linguagem já estão em `fileExtensions`.
"""

import io
import json
import shutil
import sys
import tarfile
import urllib.request
from pathlib import Path

HERE = Path(__file__).resolve().parent
UI = HERE.parent.parent
OUT = UI / "assets" / "file_icons"
PACKAGE = "material-icon-theme"


def read_tarball(args):
    if args[:1] == ["--tgz"]:
        return Path(args[1]).read_bytes()
    version = args[0] if args else (HERE / "VERSION").read_text().strip()
    url = f"https://registry.npmjs.org/{PACKAGE}/-/{PACKAGE}-{version}.tgz"
    with urllib.request.urlopen(url) as reply:
        return reply.read()


def main(args):
    data = read_tarball(args)
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tar:
        files = {
            m.name.removeprefix("package/"): tar.extractfile(m).read()
            for m in tar.getmembers()
            if m.isfile()
        }

    package = json.loads(files["package.json"])
    license_text = files["LICENSE"].decode()
    if package.get("license") != "MIT" or "MIT License" not in license_text:
        sys.exit("a licença do pacote não é mais MIT: pare e reveja (AGPL)")
    theme = json.loads(files["dist/material-icons.json"])

    used = set()

    def icon(name):
        used.add(name)
        return name

    def lower(mapping):
        return {k.lower(): icon(v) for k, v in sorted(mapping.items())}

    folders = lower(theme["folderNames"])
    folders_open = lower(theme["folderNamesExpanded"])
    # Quase toda pasta aberta é a fechada com "-open": guarda só as exceções.
    open_exceptions = {
        k: v for k, v in folders_open.items() if folders.get(k, "") + "-open" != v
    }
    manifest = {
        "version": package["version"],
        "file": icon(theme["file"]),
        "folder": icon(theme["folder"]),
        "folderOpen": icon(theme["folderExpanded"]),
        "fileNames": lower(theme["fileNames"]),
        "fileExtensions": lower(theme["fileExtensions"]),
        "folderNames": folders,
        "folderNamesOpen": open_exceptions,
    }
    for name in list(folders.values()):
        used.add(name + "-open")

    definitions = theme["iconDefinitions"]
    missing = sorted(n for n in used if n not in definitions)
    if missing:
        sys.exit(f"ícones sem definição no tema: {missing[:10]}")

    icons = OUT / "icons"
    if icons.exists():
        shutil.rmtree(icons)
    icons.mkdir(parents=True)
    for name in sorted(used):
        source = definitions[name]["iconPath"].split("/")[-1]
        (icons / f"{name}.svg").write_bytes(files[f"icons/{source}"])
    (OUT / "manifest.json").write_text(
        json.dumps(manifest, ensure_ascii=False, separators=(",", ":")) + "\n"
    )
    (HERE / "VERSION").write_text(package["version"] + "\n")
    (HERE / "LICENSE").write_text(license_text)

    size = sum(p.stat().st_size for p in icons.iterdir())
    print(
        f"{PACKAGE} {package['version']}: {len(used)} ícones "
        f"({size / 1024:.0f} KiB), manifesto "
        f"{(OUT / 'manifest.json').stat().st_size / 1024:.0f} KiB"
    )


if __name__ == "__main__":
    main(sys.argv[1:])
