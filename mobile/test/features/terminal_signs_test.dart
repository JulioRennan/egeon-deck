import 'package:egeon_ds/features/node/terminal/presentation/widgets/terminal_line_painter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('no iOS os sinais que viram emoji saem como texto', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(TerminalLinePainter.drawn('⏺ Read(a.ts) ⏸'), '● Read(a.ts) ║');
  });

  test('no computador a linha vai como veio', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
    expect(TerminalLinePainter.drawn('⏺ Read(a.ts) ⏸'), '⏺ Read(a.ts) ⏸');
  });
}
