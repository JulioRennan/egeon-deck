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

  test('linha editada perde as cores até o core responder', () {
    final h = CodeHighlights.fromSpans(spans, text);
    final next = h.carriedTo(['let a = 12;', '// fim', 'fn b() {}']);
    expect(next.runs(0), isEmpty);
    expect(tokens(next, 1), [CodeToken.comment]);
    expect(tokens(next, 2), [CodeToken.keyword, CodeToken.function]);

    final removed = h.carriedTo(['let a = 1;', 'fn b() {}']);
    expect(tokens(removed, 0), [CodeToken.keyword, CodeToken.number]);
    expect(tokens(removed, 1), [CodeToken.keyword, CodeToken.function]);

    final same = h.carriedTo(['let a = 1;', '// fim', 'fn b() {}']);
    expect(same.lines, ['let a = 1;', '// fim', 'fn b() {}']);
    expect(tokens(same, 2), [CodeToken.keyword, CodeToken.function]);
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
