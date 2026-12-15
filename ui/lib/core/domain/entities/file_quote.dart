/// Um trecho de arquivo citado no composer (`quotes` do `chat_send`): o
/// editor de arquivos cita, o chat manda (decisão 94).
class FileQuote {
  const FileQuote({required this.path, required this.from, required this.to});

  factory FileQuote.fromMap(Map<String, Object?> map) => FileQuote(
    path: map['path']! as String,
    from: (map['from']! as num).toInt(),
    to: (map['to']! as num).toInt(),
  );

  final String path;
  final int from;
  final int to;

  /// O rótulo do chip: `cart.ts:14–16` (ou `cart.ts:14`).
  String get label {
    final name = path.split('/').last;
    return from == to ? '$name:$from' : '$name:$from–$to';
  }

  Map<String, Object?> toMap() => {'path': path, 'from': from, 'to': to};

  @override
  bool operator ==(Object other) =>
      other is FileQuote &&
      other.path == path &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(path, from, to);
}
