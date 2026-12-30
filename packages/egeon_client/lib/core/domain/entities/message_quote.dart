/// Uma citação como vai no `chat_send` e volta no bloco `user` (decisão 98):
/// as linhas de um arquivo, ou um trecho solto ([snippet], o elemento da
/// prévia web), com o rótulo do chip e o comentário daquele trecho. O core
/// monta o texto que o agente lê; a bolha mostra só o chip.
class MessageQuote {
  const MessageQuote({
    this.path,
    this.from,
    this.to,
    this.label,
    this.comment,
    this.snippet,
    this.language,
  });

  factory MessageQuote.fromMap(Map<String, Object?> map) => MessageQuote(
    path: map['path'] as String?,
    from: (map['from'] as num?)?.toInt(),
    to: (map['to'] as num?)?.toInt(),
    label: map['label'] as String?,
    comment: map['comment'] as String?,
    snippet: map['snippet'] as String?,
    language: map['language'] as String?,
  );

  final String? path;
  final int? from;
  final int? to;
  final String? label;
  final String? comment;
  final String? snippet;
  final String? language;

  /// O texto do chip: o [label], senão `cart.ts:14–16`.
  String get chip {
    if (label case final label?) return label;
    final name = path?.split('/').last ?? 'trecho';
    return switch ((from, to)) {
      (final a?, final b?) when a != b => '$name:$a–$b',
      (final a?, _) => '$name:$a',
      _ => name,
    };
  }

  Map<String, Object?> toMap() => {
    'path': ?path,
    'from': ?from,
    'to': ?to,
    'label': ?label,
    'comment': ?comment,
    'snippet': ?snippet,
    'language': ?language,
  };

  @override
  bool operator ==(Object other) =>
      other is MessageQuote &&
      other.path == path &&
      other.from == from &&
      other.to == to &&
      other.label == label &&
      other.comment == comment &&
      other.snippet == snippet &&
      other.language == language;

  @override
  int get hashCode =>
      Object.hash(path, from, to, label, comment, snippet, language);
}
