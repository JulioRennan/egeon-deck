# desktop_drop 0.8.4, com um ajuste

Cópia do pacote [desktop_drop](https://pub.dev/packages/desktop_drop) 0.8.4
(Apache-2.0, `LICENSE` ao lado), sem `example/` e `test/`. Única mudança: a
`DropTarget` do macOS (`macos/desktop_drop/Sources/desktop_drop/DesktopDropPlugin.swift`)
devolve `nil` no `hitTest`. Ela cobre a janela inteira por cima da FlutterView e,
sem isso, engolia a roda, o trackpad e o clique das platform views: a prévia web
e o nó web não rolavam. O arrasto de arquivos continua, porque o AppKit acha o
destino do arrasto sem o `hitTest`. É a correção que o próprio pacote fez no
0.9.0 (MixinNetwork/flutter-plugins#436).

Também sai a linha `resolution: workspace` do `pubspec.yaml`.

Voltar ao pacote do pub.dev: migrar o `FileDropTarget` e os testes de soltar
(que simulam o canal `desktop_drop` do 0.8) para a API do 0.9 (`onDrop`,
`DropDetails`), pôr `desktop_drop: ^0.9.2` no `pubspec.yaml` e apagar esta pasta.
