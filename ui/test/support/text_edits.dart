import 'package:egeon_deck/commons/utils/text_edit.dart';

/// [edit] aplicado às linhas [lines], como o core aplica na cópia da aba.
List<String> applyEdit(List<String> lines, TextEdit edit, String lineBreak) {
  final before = lines[edit.fromLine - 1].substring(0, edit.fromColumn);
  final after = lines[edit.toLine - 1].substring(edit.toColumn);
  final middle = '$before${edit.text}$after'.split(lineBreak);
  return [
    ...lines.sublist(0, edit.fromLine - 1),
    ...middle,
    ...lines.sublist(edit.toLine),
  ];
}
