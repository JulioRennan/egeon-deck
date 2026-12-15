/// "há 2 min", "há 3 h", "ontem", "3 dias": quanto faz, para a trilha do
/// caminho e o ⌘P.
String timeAgo(DateTime? at, {DateTime? now}) {
  if (at == null) return '';
  final d = (now ?? DateTime.now()).difference(at.toLocal());
  if (d.inMinutes < 1) return 'agora';
  if (d.inHours < 1) return 'há ${d.inMinutes} min';
  if (d.inDays < 1) return 'há ${d.inHours} h';
  if (d.inDays == 1) return 'ontem';
  return '${d.inDays} dias';
}

/// "2 min" no ⌘P (sem o "há").
String shortAgo(DateTime? at, {DateTime? now}) =>
    timeAgo(at, now: now).replaceFirst('há ', '');

/// O carimbo do histórico: a hora, se foi hoje; "ontem"; ou "3 dias".
String historyStamp(DateTime? at, {DateTime? now}) {
  if (at == null) return '';
  final local = at.toLocal();
  final today = now ?? DateTime.now();
  final sameDay =
      local.year == today.year &&
      local.month == today.month &&
      local.day == today.day;
  if (sameDay) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.hour)}:${two(local.minute)}';
  }
  return timeAgo(at, now: today);
}

/// O nome da linguagem na barra de status: "TypeScript".
String languageLabel(String language) => switch (language) {
  'typescript' => 'TypeScript',
  'javascript' => 'JavaScript',
  'json' => 'JSON',
  'yaml' => 'YAML',
  'toml' => 'TOML',
  'html' => 'HTML',
  'css' => 'CSS',
  'sql' => 'SQL',
  'cpp' => 'C++',
  'c' => 'C',
  'go' => 'Go',
  'plaintext' => 'Texto',
  final other =>
    other.isEmpty ? '' : '${other[0].toUpperCase()}${other.substring(1)}',
};
