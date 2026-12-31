import 'dart:math' as math;

/// Como as linhas andaram de um texto para o seguinte: o miolo trocado, entre
/// as linhas iguais do começo e do fim. Leva a marca de um comentário junto
/// quando o agente (ou você) mexe no arquivo.
class LineShift {
  const LineShift._(this._head, this._oldEnd, this._newEnd);

  /// Nulo quando nada mudou.
  static LineShift? between(List<String> old, List<String> next) {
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
    return LineShift._(head, old.length - tail, next.length - tail);
  }

  /// Linhas iguais no começo, e a última linha trocada antes e depois.
  final int _head;
  final int _oldEnd;
  final int _newEnd;

  /// Onde foram parar as linhas [from]..[to] (1-based). As que mudaram viram
  /// as que entraram no lugar.
  ({int from, int to}) apply(int from, int to) {
    final delta = _newEnd - _oldEnd;
    if (to <= _head) return (from: from, to: to);
    if (from > _oldEnd) return (from: from + delta, to: to + delta);
    final start = math.min(from, _head + 1);
    final end = to > _oldEnd ? to + delta : _newEnd;
    return (from: start, to: math.max(start, end));
  }
}
