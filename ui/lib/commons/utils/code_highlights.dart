import 'dart:math' as math;

/// O tipo de um trecho colorido pelo tree-sitter (decisão 96). A ordem é a da
/// tabela do contrato: o índice é o que vai no fio.
enum CodeToken {
  comment,
  keyword,
  string,
  escape,
  number,
  constant,
  function,
  type,
  variable,
  parameter,
  property,
  builtin,
  namespace,
  macro,
  operator,
  punctuation,
  tag,
  attribute,
  label,
}

/// Um trecho de uma linha: coluna e tamanho em unidades UTF-16.
typedef CodeRun = ({int column, int length, CodeToken token});

/// As cores de um texto que o core Rust mandou, por linha, junto das linhas a
/// que elas valem: assim dá para levá-las a um texto editado depois.
final class CodeHighlights {
  CodeHighlights._(this._lines, this._runs);

  /// [spans] é a lista plana do contrato (`[linha, coluna, tamanho, tipo, …]`,
  /// linha 1-based) para o [text]. Tipo fora da tabela vira texto comum.
  factory CodeHighlights.fromSpans(List<int> spans, String text) =>
      CodeHighlights.forLines(spans, splitLines(text));

  /// O mesmo, com o texto já quebrado em linhas.
  factory CodeHighlights.forLines(List<int> spans, List<String> lines) =>
      CodeHighlights._(lines, _byLine(spans, lines.length, 0));

  /// Os trechos agrupados por linha (0-based) a partir de [first]; linha fora
  /// e tipo fora da tabela ficam de fora.
  static List<List<CodeRun>> _byLine(List<int> spans, int count, int first) {
    final runs = List<List<CodeRun>>.filled(count, const []);
    for (var i = 0; i + 3 < spans.length; i += 4) {
      final line = spans[i] - 1 - first;
      final kind = spans[i + 3];
      if (line < 0 || line >= count) continue;
      if (kind < 0 || kind >= CodeToken.values.length) continue;
      final run = (
        column: spans[i + 1],
        length: spans[i + 2],
        token: CodeToken.values[kind],
      );
      final current = runs[line];
      if (current.isEmpty) {
        runs[line] = [run];
      } else {
        current.add(run);
      }
    }
    return runs;
  }

  final List<String> _lines;
  final List<List<CodeRun>> _runs;

  /// As linhas a que estas cores valem.
  List<String> get lines => _lines;

  /// Os trechos da linha [index] (0-based), em ordem e sem sobreposição.
  List<CodeRun> runs(int index) =>
      index >= 0 && index < _runs.length ? _runs[index] : const [];

  /// As mesmas cores levadas para [next]: as linhas iguais do começo e do fim
  /// ficam com as suas; as do meio, que mudaram, ficam sem cor até o core
  /// responder.
  CodeHighlights carriedTo(List<String> next) {
    if (identical(next, _lines)) return this;
    final shortest = math.min(_lines.length, next.length);
    var head = 0;
    while (head < shortest && _lines[head] == next[head]) {
      head++;
    }
    if (head == _lines.length && head == next.length) {
      return CodeHighlights._(next, _runs);
    }
    var tail = 0;
    while (tail < shortest - head &&
        _lines[_lines.length - 1 - tail] == next[next.length - 1 - tail]) {
      tail++;
    }
    final shift = _lines.length - next.length;
    return CodeHighlights._(next, [
      for (var i = 0; i < next.length; i++)
        if (i < head)
          _runs[i]
        else if (i >= next.length - tail)
          _runs[i + shift]
        else
          const [],
    ]);
  }

  /// As cores de [lines] com as linhas [from]..[to] (1-based, inclusas)
  /// trocadas pelos [spans] que o core refez; as outras levadas como em
  /// [carriedTo].
  CodeHighlights patched(
    List<String> lines,
    int from,
    int to,
    List<int> spans,
  ) {
    final carried = carriedTo(lines);
    final first = math.max(0, from - 1);
    final last = math.min(lines.length, to);
    if (first >= last) return carried;
    final fresh = _byLine(spans, last - first, first);
    final runs = identical(carried._runs, _runs) ? [..._runs] : carried._runs;
    runs.setRange(first, last, fresh);
    return CodeHighlights._(lines, runs);
  }

  /// As linhas de [text] como o editor as conta: `\r\n` ou `\n` quebram.
  static List<String> splitLines(String text) {
    final lines = text.split('\n');
    if (!text.contains('\r')) return lines;
    return [
      for (final l in lines)
        l.endsWith('\r') ? l.substring(0, l.length - 1) : l,
    ];
  }
}
