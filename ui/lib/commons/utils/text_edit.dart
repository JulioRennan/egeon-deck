import 'dart:math' as math;

/// Uma troca de texto: de `(fromLine, fromColumn)` até `(toLine, toColumn)` do
/// texto anterior vira [text]. Linha 1-based, coluna em unidades UTF-16
/// 0-based, como no `file_syntax` incremental (rodada de desempenho).
typedef TextEdit = ({
  int fromLine,
  int fromColumn,
  int toLine,
  int toColumn,
  String text,
});

/// A troca que leva as linhas [old] a [next], pelas linhas iguais do começo e
/// do fim; nula sem mudança. [lineBreak] é a quebra que o texto usa. A troca
/// é de linhas inteiras: quem a recebe recolore ao menos essas.
TextEdit? lineEdit(List<String> old, List<String> next, String lineBreak) {
  if (identical(old, next)) return null;
  final shortest = math.min(old.length, next.length);
  var head = 0;
  while (head < shortest && old[head] == next[head]) {
    head++;
  }
  if (head == old.length && head == next.length) return null;
  var tail = 0;
  while (tail < shortest - head &&
      old[old.length - 1 - tail] == next[next.length - 1 - tail]) {
    tail++;
  }
  final inserted = next.sublist(head, next.length - tail);
  if (tail > 0) {
    // Há uma linha igual depois: troca até o começo dela, cada linha nova com
    // a sua quebra.
    return (
      fromLine: head + 1,
      fromColumn: 0,
      toLine: old.length - tail + 1,
      toColumn: 0,
      text: inserted.map((l) => '$l$lineBreak').join(),
    );
  }
  final lastLine = old.length;
  final lastColumn = old.last.length;
  if (head == old.length) {
    // Linhas novas no fim.
    return (
      fromLine: lastLine,
      fromColumn: lastColumn,
      toLine: lastLine,
      toColumn: lastColumn,
      text: lineBreak + inserted.join(lineBreak),
    );
  }
  if (head == next.length) {
    // Linhas tiradas do fim: a quebra antes delas sai junto.
    return (
      fromLine: head,
      fromColumn: next[head - 1].length,
      toLine: lastLine,
      toColumn: lastColumn,
      text: '',
    );
  }
  return (
    fromLine: head + 1,
    fromColumn: 0,
    toLine: lastLine,
    toColumn: lastColumn,
    text: inserted.join(lineBreak),
  );
}
