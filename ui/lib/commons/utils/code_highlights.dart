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

  /// As mesmas cores levadas para [next], como o VS Code faz enquanto não
  /// chega o token novo: as linhas iguais do começo e do fim ficam com as
  /// suas; nas que mudaram, os trechos antes da troca ficam, os depois andam
  /// junto, e o trecho que contém a troca (ou termina nela) cresce ou encolhe.
  /// Sem cor fica só o texto novo que não cabe num trecho, como linhas
  /// coladas: apagar a linha a cada tecla até o core responder é o que pisca.
  CodeHighlights carriedTo(List<String> next) {
    if (identical(next, _lines)) return this;
    final old = _lines;
    final shortest = math.min(old.length, next.length);
    var head = 0;
    while (head < shortest && old[head] == next[head]) {
      head++;
    }
    if (head == old.length && head == next.length) {
      return CodeHighlights._(next, _runs);
    }
    var tail = 0;
    while (tail < shortest - head &&
        old[old.length - 1 - tail] == next[next.length - 1 - tail]) {
      tail++;
    }
    var first = head;
    var oldEnd = old.length - tail;
    var newEnd = next.length - tail;
    // Um lado sem linha nenhuma não diz onde fica a quebra: entra a vizinha
    // igual, e a troca vira texto com a quebra dentro.
    if (first == oldEnd || first == newEnd) {
      if (tail > 0) {
        oldEnd++;
        newEnd++;
      } else {
        first--;
      }
    }
    return CodeHighlights._(next, [
      ..._runs.sublist(0, first),
      ..._carried(
        old.sublist(first, oldEnd),
        next.sublist(first, newEnd),
        _runs.sublist(first, oldEnd),
      ),
      ..._runs.sublist(oldEnd),
    ]);
  }

  /// Os trechos das linhas [old] levados às linhas [next] por uma troca só:
  /// o começo e o fim iguais, caractere a caractere.
  static List<List<CodeRun>> _carried(
    List<String> old,
    List<String> next,
    List<List<CodeRun>> runs,
  ) {
    final before = old.join('\n');
    final after = next.join('\n');
    final limit = math.min(before.length, after.length);
    var p = 0;
    while (p < limit && before.codeUnitAt(p) == after.codeUnitAt(p)) {
      p++;
    }
    var s = 0;
    while (s < limit - p &&
        before.codeUnitAt(before.length - 1 - s) ==
            after.codeUnitAt(after.length - 1 - s)) {
      s++;
    }
    final q = before.length - s;
    final delta = after.length - before.length;
    final starts = <int>[];
    var at = 0;
    for (final line in next) {
      starts.add(at);
      at += line.length + 1;
    }
    final out = List<List<CodeRun>?>.filled(next.length, null);
    var line = 0;
    void put(int from, int to, CodeToken token) {
      if (to <= from) return;
      while (line + 1 < starts.length && starts[line + 1] <= from) {
        line++;
      }
      while (line > 0 && starts[line] > from) {
        line--;
      }
      final column = from - starts[line];
      final end = math.min(to - starts[line], next[line].length);
      if (end <= column) return;
      (out[line] ??= []).add((
        column: column,
        length: end - column,
        token: token,
      ));
    }

    // Texto com quebra não cresce trecho: Enter leva cada lado para a sua
    // linha, e as linhas coladas esperam o core.
    var grown = after.substring(p, q + delta).contains('\n');
    var start = 0;
    for (var i = 0; i < old.length; i++) {
      final length = old[i].length;
      for (final run in runs[i]) {
        final int a = start + math.min(run.column, length);
        final int b = start + math.min(run.column + run.length, length);
        if (b <= a) continue;
        if (!grown && a <= p && q <= b) {
          grown = true;
          put(a, b + delta, run.token);
          continue;
        }
        if (a < p) put(a, math.min(b, p), run.token);
        if (b > q) put(math.max(a, q) + delta, b + delta, run.token);
      }
      start += length + 1;
    }
    return [for (final runs in out) runs ?? const []];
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
