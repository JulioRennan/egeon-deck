import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// A `DropTarget` nativa do `desktop_drop` cobre a janela por cima da
/// FlutterView: sem o `hitTest` nulo, a roda, o trackpad e o clique não chegam
/// às platform views (a prévia web e o nó web não rolam). O teste trava a
/// cópia ajustada no lugar do pacote do pub.dev até a migração para o 0.9.
void main() {
  test('o desktop_drop é a cópia de third_party, com o hitTest nulo no '
      'macOS', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(
      pubspec,
      contains('desktop_drop:\n    path: third_party/desktop_drop'),
    );
    final plugin = File(
      'third_party/desktop_drop/macos/desktop_drop/Sources/desktop_drop/'
      'DesktopDropPlugin.swift',
    ).readAsStringSync();
    final target = plugin.substring(plugin.indexOf('class DropTarget'));
    expect(
      target,
      contains('override func hitTest(_ point: NSPoint) -> NSView? { nil }'),
    );
  });
}
