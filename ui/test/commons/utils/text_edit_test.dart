import 'dart:math';

import 'package:egeon_deck/commons/utils/text_edit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/text_edits.dart';

/// A troca por linhas do `file_syntax` incremental: aplicada às linhas de
/// antes, dá as de depois, em qualquer ponto do texto.
void main() {
  test('linha editada no meio: de uma linha até o começo da seguinte', () {
    final edit = lineEdit(['a', 'b', 'c'], ['a', 'bx', 'c'], '\n')!;
    expect(edit, (
      fromLine: 2,
      fromColumn: 0,
      toLine: 3,
      toColumn: 0,
      text: 'bx\n',
    ));
  });

  test('linhas novas e tiradas no fim', () {
    expect(lineEdit(['a'], ['a', 'b'], '\n'), (
      fromLine: 1,
      fromColumn: 1,
      toLine: 1,
      toColumn: 1,
      text: '\nb',
    ));
    expect(lineEdit(['a', 'b', 'c'], ['a'], '\n'), (
      fromLine: 1,
      fromColumn: 1,
      toLine: 3,
      toColumn: 1,
      text: '',
    ));
    expect(lineEdit(['a', 'b'], ['a', 'bc'], '\n'), (
      fromLine: 2,
      fromColumn: 0,
      toLine: 2,
      toColumn: 1,
      text: 'bc',
    ));
  });

  test('sem mudança, nada; CRLF usa a quebra do texto', () {
    expect(lineEdit(['a'], ['a'], '\n'), isNull);
    expect(lineEdit(['a', 'c'], ['a', 'b', 'c'], '\r\n')!.text, 'b\r\n');
  });

  test('aplicada às linhas de antes, dá as de depois (sorteio)', () {
    final random = Random(96);
    String word() => String.fromCharCodes([
      for (var i = random.nextInt(4); i > 0; i--) 97 + random.nextInt(3),
    ]);
    for (var round = 0; round < 2000; round++) {
      final old = [for (var i = random.nextInt(6) + 1; i > 0; i--) word()];
      final next = [...old];
      for (var n = random.nextInt(3) + 1; n > 0; n--) {
        final at = random.nextInt(next.length + 1);
        switch (random.nextInt(3)) {
          case 0:
            next.insert(at, word());
          case 1 when next.length > 1 && at < next.length:
            next.removeAt(at);
          default:
            if (at < next.length) next[at] = word();
        }
      }
      final edit = lineEdit(old, next, '\n');
      if (edit == null) {
        expect(next, old);
        continue;
      }
      expect(applyEdit(old, edit, '\n'), next, reason: '$old → $next: $edit');
    }
  });
}
