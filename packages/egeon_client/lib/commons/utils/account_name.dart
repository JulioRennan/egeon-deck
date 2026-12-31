/// O nome de uma conta pela pasta de configuração do CLI: `.claude-agro-key` é
/// "Agro key", `~/.codex-work` é "Work"; a pasta padrão é o próprio CLI
/// ("Claude").
String accountName(String path) {
  final folder = path.split(RegExp(r'[/\\]')).last;
  final match = RegExp(
    r'^(?:\.([A-Za-z0-9]+)|(claude))(?:[-_ ]+(.*))?$',
  ).firstMatch(folder);
  final cli = match?.group(1) ?? match?.group(2) ?? folder;
  final rest = match?.group(3) ?? '';
  final name = (rest.isEmpty ? cli : rest)
      .replaceAll(RegExp('[-_]+'), ' ')
      .trim();
  return name.isEmpty ? name : name[0].toUpperCase() + name.substring(1);
}
