/// Quem mexeu por último num arquivo: o destino padrão da revisão.
class PreviewTouch {
  const PreviewTouch({required this.node, this.at});

  factory PreviewTouch.fromMap(Map<String, Object?> map) => PreviewTouch(
    node: map['node']! as String,
    at: DateTime.tryParse(map['at'] as String? ?? ''),
  );

  final String node;
  final DateTime? at;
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
  );

  final String path;
  final bool exists;
  final bool binary;
  final bool tooLarge;
  final String? text;
  final PreviewTouch? last;
}
