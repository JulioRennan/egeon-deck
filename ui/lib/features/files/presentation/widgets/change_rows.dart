import '../../../../commons/widgets/eg/diff_view.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../../domain/entities/change_set.dart';

/// As linhas do diff de um arquivo, com uma dobra onde o git pulou linhas
/// iguais. Lado a lado, a remoção fica ao lado da adição que a substitui; no
/// unificado, as remoções do bloco vêm antes das adições, como no git.
List<DiffRow> changeRows(
  List<DiffHunk> hunks, {
  DiffMode mode = DiffMode.sideBySide,
}) {
  final rows = <DiffRow>[];
  for (final hunk in hunks) {
    if (hunk.old > 1 || hunk.now > 1 || rows.isNotEmpty) {
      rows.add(DiffRow.fold(hunk.about.isEmpty ? '…' : '… ${hunk.about}'));
    }
    var old = hunk.old;
    var now = hunk.now;
    final gone = <DiffCell>[];
    final fresh = <DiffCell>[];
    void flush() {
      if (mode == DiffMode.unified) {
        rows
          ..addAll([for (final c in gone) DiffRow(left: c)])
          ..addAll([for (final c in fresh) DiffRow(right: c)]);
      } else {
        final n = gone.length > fresh.length ? gone.length : fresh.length;
        for (var i = 0; i < n; i++) {
          rows.add(
            DiffRow(
              left: gone.elementAtOrNull(i),
              right: fresh.elementAtOrNull(i),
            ),
          );
        }
      }
      gone.clear();
      fresh.clear();
    }

    for (final line in hunk.lines) {
      final text = line.isEmpty ? '' : line.substring(1);
      if (line.startsWith('-')) {
        // Remoção depois de adição é outro bloco.
        if (fresh.isNotEmpty) flush();
        gone.add(DiffCell(old++, text, sign: DiffSign.removed));
      } else if (line.startsWith('+')) {
        fresh.add(DiffCell(now++, text, sign: DiffSign.added));
      } else {
        flush();
        final right = DiffCell(now++, text);
        final left = DiffCell(old++, text);
        rows.add(
          mode == DiffMode.unified
              ? DiffRow(right: right)
              : DiffRow(left: left, right: right),
        );
      }
    }
    flush();
  }
  return rows;
}

/// [rows] de volta a texto de diff, para o agente ler, e as linhas do arquivo
/// que elas cobrem: as de agora ou, se só há remoção, as de antes.
({String text, int from, int to}) diffText(List<DiffRow> rows) {
  final out = <String>[];
  final fresh = <String>[];
  final now = <int>[];
  final old = <int>[];
  void flush() {
    out.addAll(fresh);
    fresh.clear();
  }

  for (final row in rows) {
    if (row.fold case final fold?) {
      flush();
      out.add('@@ $fold @@');
      continue;
    }
    final left = row.left;
    final right = row.right;
    if (left != null) old.add(left.n);
    if (right != null) now.add(right.n);
    if (right != null && right.sign == null) {
      flush();
      out.add(' ${right.text}');
      continue;
    }
    if (left != null) out.add('-${left.text}');
    if (right != null) fresh.add('+${right.text}');
  }
  flush();
  final lines = now.isEmpty ? old : now;
  return (
    text: out.join('\n'),
    from: lines.firstOrNull ?? 1,
    to: lines.lastOrNull ?? 1,
  );
}

/// As linhas do diff de [path] que [rows] cobre, pela numeração delas: valem
/// no unificado e no lado a lado.
DiffSpan spanOf(String path, List<DiffRow> rows) {
  final now = [for (final r in rows) ?r.right];
  final old = [
    for (final r in rows)
      if (r.left case final cell? when cell.sign == DiffSign.removed) cell.n,
  ];
  return (
    path: path,
    now: now.isEmpty ? null : (from: now.first.n, to: now.last.n),
    old: old.isEmpty ? null : (from: old.first, to: old.last),
    head: now.firstOrNull?.text,
  );
}

/// Onde [span] está em [rows], da primeira à última; nulo se saiu do diff. Num
/// diff que muda com a pasta as linhas andam: vale a mais próxima com o mesmo
/// texto da primeira.
({int first, int last})? rowsOf(List<DiffRow> rows, DiffSpan span) {
  var shift = 0;
  if ((span.now, span.head) case (
    final now?,
    final head?,
  ) when head.trim().length > 3) {
    int? best;
    for (final row in rows) {
      final cell = row.right;
      if (cell == null || cell.text != head) continue;
      final off = cell.n - now.from;
      if (best == null || off.abs() < best.abs()) best = off;
    }
    shift = best ?? 0;
  }
  bool covers(DiffRow row) {
    final right = row.right;
    final left = row.left;
    if ((right, span.now) case (
      final cell?,
      final now?,
    ) when cell.n >= now.from + shift && cell.n <= now.to + shift) {
      return true;
    }
    if ((left, span.old) case (final cell?, final old?)
        when cell.sign == DiffSign.removed &&
            cell.n >= old.from &&
            cell.n <= old.to) {
      return true;
    }
    return false;
  }

  final first = rows.indexWhere(covers);
  return first < 0 ? null : (first: first, last: rows.lastIndexWhere(covers));
}
