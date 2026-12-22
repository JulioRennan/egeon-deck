/// "há 2 min", "há 3 h", "ontem", "3 dias": quanto faz, para a trilha do
/// caminho, o ⌘P e o pé da prévia web.
String timeAgo(DateTime? at, {DateTime? now}) {
  if (at == null) return '';
  final d = (now ?? DateTime.now()).difference(at.toLocal());
  if (d.inMinutes < 1) return 'agora';
  if (d.inHours < 1) return 'há ${d.inMinutes} min';
  if (d.inDays < 1) return 'há ${d.inHours} h';
  if (d.inDays == 1) return 'ontem';
  return '${d.inDays} dias';
}
