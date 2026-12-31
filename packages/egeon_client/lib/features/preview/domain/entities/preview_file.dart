/// Quem mexeu por último num arquivo: o destino padrão da revisão.
class PreviewTouch {
  const PreviewTouch({required this.node, this.at, this.read = false});

  factory PreviewTouch.fromMap(Map<String, Object?> map) => PreviewTouch(
    node: map['node']! as String,
    at: DateTime.tryParse(map['at'] as String? ?? ''),
    read: map['kind'] == 'read',
  );

  final String node;
  final DateTime? at;

  /// Só leu, sem mudar nada.
  final bool read;
}

/// O que a prévia lê do tópico `file/<bancada>/<caminho>`: o texto e quem o
/// escreveu por último. O resto do quadro é do editor.
class PreviewFile {
  const PreviewFile({
    required this.path,
    this.exists = true,
    this.binary = false,
    this.tooLarge = false,
    this.text,
    this.last,
    this.lockedBy,
  });

  factory PreviewFile.fromMap(Map<String, Object?> map) => PreviewFile(
    path: map['path']! as String,
    exists: map['exists'] as bool? ?? true,
    binary: map['binary'] as bool? ?? false,
    tooLarge: map['too_large'] as bool? ?? false,
    text: map['text'] as String?,
    last: switch (map['last']) {
      final Map<String, Object?> last => PreviewTouch.fromMap(last),
      _ => null,
    },
    lockedBy: map['locked_by'] as String?,
  );

  final String path;
  final bool exists;
  final bool binary;
  final bool tooLarge;
  final String? text;
  final PreviewTouch? last;

  /// O agente que está no meio de um turno em que já editou o arquivo.
  final String? lockedBy;
}
