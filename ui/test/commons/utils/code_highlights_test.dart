import 'dart:convert';
import 'dart:math' as math;

import 'package:egeon_deck/commons/utils/code_highlights.dart';
import 'package:flutter_test/flutter_test.dart';

/// Os trechos da decisão 96: a lista plana do contrato vira trechos por linha,
/// e a edição leva as cores das linhas que não mudaram.
void main() {
  const text = 'let a = 1;\n// fim\nfn b() {}';
  final spans = [
    1, 0, 3, 1, // let: keyword
    1, 8, 1, 4, // 1: number
    2, 0, 6, 0, // // fim: comment
    3, 0, 2, 1, // fn: keyword
    3, 3, 1, 6, // b: function
  ];

  List<CodeToken> tokens(CodeHighlights h, int line) => [
    for (final r in h.runs(line)) r.token,
  ];

  test('a lista plana vira trechos por linha, na ordem da tabela', () {
    final h = CodeHighlights.fromSpans(spans, text);
    expect(h.lines, ['let a = 1;', '// fim', 'fn b() {}']);
    expect(h.runs(0), [
      (column: 0, length: 3, token: CodeToken.keyword),
      (column: 8, length: 1, token: CodeToken.number),
    ]);
    expect(tokens(h, 1), [CodeToken.comment]);
    expect(tokens(h, 2), [CodeToken.keyword, CodeToken.function]);
    expect(h.runs(3), isEmpty);
    expect(CodeToken.values, hasLength(19));
    expect(CodeToken.values[18], CodeToken.label);
  });

  test('tipo fora da tabela e linha fora do texto não viram trecho', () {
    final h = CodeHighlights.fromSpans([1, 0, 1, 19, 9, 0, 1, 1, 1, 0], text);
    expect(h.runs(0), isEmpty);
    expect([for (var i = 0; i < 3; i++) ...h.runs(i)], isEmpty);
  });

  test('CRLF conta as linhas como o editor', () {
    final h = CodeHighlights.fromSpans([2, 0, 2, 1], 'a\r\nfn x');
    expect(h.lines, ['a', 'fn x']);
    expect(tokens(h, 1), [CodeToken.keyword]);
  });

  test('linha nova no meio: as de cima e as de baixo ficam com as suas', () {
    final h = CodeHighlights.fromSpans(spans, text);
    final next = h.carriedTo(['let a = 1;', 'nova', '// fim', 'fn b() {}']);
    expect(tokens(next, 0), [CodeToken.keyword, CodeToken.number]);
    expect(next.runs(1), isEmpty);
    expect(tokens(next, 2), [CodeToken.comment]);
    expect(tokens(next, 3), [CodeToken.keyword, CodeToken.function]);
  });

  test('digitar no fim de um trecho o estende até o core responder', () {
    final h = CodeHighlights.fromSpans(spans, text);
    final next = h.carriedTo(['let a = 12;', '// fim', 'fn b() {}']);
    expect(next.runs(0), [
      (column: 0, length: 3, token: CodeToken.keyword),
      (column: 8, length: 2, token: CodeToken.number),
    ]);
    expect(tokens(next, 1), [CodeToken.comment]);
    expect(tokens(next, 2), [CodeToken.keyword, CodeToken.function]);

    final removed = h.carriedTo(['let a = 1;', 'fn b() {}']);
    expect(tokens(removed, 0), [CodeToken.keyword, CodeToken.number]);
    expect(tokens(removed, 1), [CodeToken.keyword, CodeToken.function]);

    final same = h.carriedTo(['let a = 1;', '// fim', 'fn b() {}']);
    expect(same.lines, ['let a = 1;', '// fim', 'fn b() {}']);
    expect(tokens(same, 2), [CodeToken.keyword, CodeToken.function]);
  });

  group('a linha editada não perde as cores (o editor piscava)', () {
    // `const total = price;` → const, total, =, price, ;
    final h = CodeHighlights.fromSpans([
      1, 0, 5, 1, // const
      1, 6, 5, 8, // total
      1, 12, 1, 14, // =
      1, 14, 5, 8, // price
      1, 19, 1, 15, // ;
      2, 0, 6, 0, // // fim
    ], 'const total = price;\n// fim');

    test('no meio de um identificador ele cresce; os depois andam', () {
      final next = h.carriedTo(['const totXal = price;', '// fim']);
      expect(next.runs(0), [
        (column: 0, length: 5, token: CodeToken.keyword),
        (column: 6, length: 6, token: CodeToken.variable),
        (column: 13, length: 1, token: CodeToken.operator),
        (column: 15, length: 5, token: CodeToken.variable),
        (column: 20, length: 1, token: CodeToken.punctuation),
      ]);
      expect(tokens(next, 1), [CodeToken.comment]);
    });

    test('apagar encolhe o trecho; apagar o trecho inteiro o tira', () {
      final shorter = h.carriedTo(['const tota = price;', '// fim']);
      expect(shorter.runs(0)[1], (
        column: 6,
        length: 4,
        token: CodeToken.variable,
      ));
      expect(shorter.runs(0)[3].column, 13);

      final gone = h.carriedTo(['const  = price;', '// fim']);
      expect(tokens(gone, 0), [
        CodeToken.keyword,
        CodeToken.operator,
        CodeToken.variable,
        CodeToken.punctuation,
      ]);
    });

    test('Enter quebra levando os trechos de cada lado; apagar junta', () {
      final broken = h.carriedTo(['const total =', '  price;', '// fim']);
      expect(tokens(broken, 0), [
        CodeToken.keyword,
        CodeToken.variable,
        CodeToken.operator,
      ]);
      expect(broken.runs(1), [
        (column: 2, length: 5, token: CodeToken.variable),
        (column: 7, length: 1, token: CodeToken.punctuation),
      ]);
      expect(tokens(broken, 2), [CodeToken.comment]);

      final joined = broken.carriedTo(['const total =  price;', '// fim']);
      expect(joined.runs(0)[3], (
        column: 15,
        length: 5,
        token: CodeToken.variable,
      ));
      expect(joined.runs(0), hasLength(5));

      final split = h.carriedTo(['const to', 'tal = price;', '// fim']);
      expect(split.runs(0).last, (
        column: 6,
        length: 2,
        token: CodeToken.variable,
      ));
      expect(split.runs(1).first, (
        column: 0,
        length: 3,
        token: CodeToken.variable,
      ));
    });

    test('colar várias linhas: só as linhas novas ficam sem cor', () {
      final pasted = h.carriedTo([
        'const total = pr',
        'nova()',
        'outra',
        'ice;',
        '// fim',
      ]);
      expect(tokens(pasted, 0), [
        CodeToken.keyword,
        CodeToken.variable,
        CodeToken.operator,
        CodeToken.variable,
      ]);
      expect(pasted.runs(1), isEmpty);
      expect(pasted.runs(2), isEmpty);
      expect(pasted.runs(3), [
        (column: 0, length: 3, token: CodeToken.variable),
        (column: 3, length: 1, token: CodeToken.punctuation),
      ]);
      expect(tokens(pasted, 4), [CodeToken.comment]);
    });

    test('resposta atrasada vale para o texto que já andou', () {
      // O core pintou `const total = price;`; a tela já tem mais duas teclas.
      final late = h.carriedTo(['const totalXY = price;', '// fim']);
      expect(tokens(late, 0), hasLength(5));
      expect(late.runs(0)[1].length, 7);
    });

    test('a cada tecla, o que tinha cor continua com cor', () {
      // Digita e apaga ao acaso (Enter incluso) num texto todo colorido: a
      // conta de caracteres com cor só cai pelo que a tecla apagou.
      final random = math.Random(96);
      const alphabet = 'abcxyz_ ();\n';
      var lines = ['fn soma(a, b) {', '  let total = a + b;', '  total', '}'];
      var colors = CodeHighlights.fromSpans([
        for (var l = 0; l < lines.length; l++)
          for (final m in RegExp(r'\S+').allMatches(lines[l])) ...[
            l + 1,
            m.start,
            m.end - m.start,
            l % CodeToken.values.length,
          ],
      ], lines.join('\n'));
      int colored(CodeHighlights h) {
        var n = 0;
        for (var l = 0; l < h.lines.length; l++) {
          for (final r in h.runs(l)) {
            n += math.max(0, math.min(r.length, h.lines[l].length - r.column));
          }
        }
        return n;
      }

      for (var round = 0; round < 3000; round++) {
        final text = lines.join('\n');
        final at = random.nextInt(text.length + 1);
        final String next;
        var removed = 0;
        if (random.nextInt(3) == 0 && at > 0) {
          next = text.substring(0, at - 1) + text.substring(at);
          removed = 1;
        } else {
          next =
              text.substring(0, at) +
              alphabet[random.nextInt(alphabet.length)] +
              text.substring(at);
        }
        final before = colored(colors);
        lines = CodeHighlights.splitLines(next);
        colors = colors.carriedTo(lines);
        expect(colors.lines, lines);
        expect(
          colored(colors),
          greaterThanOrEqualTo(before - removed),
          reason: 'rodada $round: ${jsonEncode(lines)}',
        );
        for (var l = 0; l < lines.length; l++) {
          var end = 0;
          for (final r in colors.runs(l)) {
            expect(r.column, greaterThanOrEqualTo(end), reason: 'em ordem');
            expect(r.column + r.length, lessThanOrEqualTo(lines[l].length));
            end = r.column + r.length;
          }
        }
      }
    });
  });

  test('o remendo troca só as linhas from..to e leva as outras', () {
    final h = CodeHighlights.fromSpans(spans, text);
    final edited = h.patched(
      ['let a = 1;', '// fim', 'fn b() {}!'],
      3,
      3,
      [3, 0, 2, 13, 1, 0, 3, 5],
    );
    expect(tokens(edited, 0), [CodeToken.keyword, CodeToken.number]);
    expect(tokens(edited, 1), [CodeToken.comment]);
    expect(tokens(edited, 2), [CodeToken.macro], reason: 'trecho fora some');

    final inserted = h.patched(
      ['use x;', 'let a = 1;', '// fim', 'fn b() {}'],
      1,
      1,
      [1, 0, 3, 1],
    );
    expect(tokens(inserted, 0), [CodeToken.keyword]);
    expect(tokens(inserted, 1), [CodeToken.keyword, CodeToken.number]);
    expect(tokens(inserted, 3), [CodeToken.keyword, CodeToken.function]);
    expect(tokens(h, 2), [CodeToken.keyword, CodeToken.function]);
  });
}
