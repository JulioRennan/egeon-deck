/// O que se digita num campo de hora em "HH:MM": aceita "8", "8:5", "830" e
/// "08h30". Nulo quando não é uma hora do dia.
String? clockOf(String typed) {
  final text = typed.trim().toLowerCase().replaceAll(RegExp('[h.]'), ':');
  final RegExpMatch? match;
  if (text.contains(':')) {
    match = RegExp(r'^(\d{1,2}):(\d{0,2})$').firstMatch(text);
  } else {
    // Sem separador, os dois últimos dígitos são os minutos.
    match =
        RegExp(r'^(\d{1,2})()$').firstMatch(text) ??
        RegExp(r'^(\d{1,2})(\d{2})$').firstMatch(text);
  }
  if (match == null) return null;
  final hour = int.parse(match.group(1)!);
  final minute = int.tryParse(match.group(2)!) ?? 0;
  if (hour > 23 || minute > 59) return null;
  return '${'$hour'.padLeft(2, '0')}:${'$minute'.padLeft(2, '0')}';
}
