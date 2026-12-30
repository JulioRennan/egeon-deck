/// Um trecho de linhas (1-based, `to` incluso) que um agente escreveu.
class LineSpan {
  const LineSpan({required this.from, required this.to, required this.node});

  factory LineSpan.fromMap(Map<String, Object?> map) => LineSpan(
    from: (map['from']! as num).toInt(),
    to: (map['to']! as num).toInt(),
    node: map['node']! as String,
  );

  final int from;
  final int to;
  final String node;

  bool contains(int line) => line >= from && line <= to;

  Map<String, Object?> toMap() => {'from': from, 'to': to, 'node': node};
}

enum TouchKind {
  edit,
  read;

  static TouchKind fromWire(Object? raw) => raw == 'read' ? read : edit;
}

/// O último agente que editou ou leu o arquivo.
class FileTouch {
  const FileTouch({required this.node, required this.kind, this.at});

  factory FileTouch.fromMap(Map<String, Object?> map) => FileTouch(
    node: map['node']! as String,
    kind: TouchKind.fromWire(map['kind']),
    at: DateTime.tryParse(map['at'] as String? ?? ''),
  );

  final String node;
  final TouchKind kind;
  final DateTime? at;

  Map<String, Object?> toMap() => {
    'node': node,
    'kind': kind.name,
    'at': ?at?.toUtc().toIso8601String(),
  };
}

/// Um item do histórico do arquivo: turno de agente ou commit.
sealed class FileEvent {
  const FileEvent({this.at});

  factory FileEvent.fromMap(Map<String, Object?> map) {
    final at = DateTime.tryParse(map['at'] as String? ?? '');
    int? n(String k) => (map[k] as num?)?.toInt();
    return switch (map['kind']) {
      'commit' => FileCommit(
        sha: map['sha'] as String? ?? '',
        author: map['author'] as String? ?? '',
        mine: map['mine'] as bool? ?? false,
        subject: map['subject'] as String? ?? '',
        at: at,
      ),
      'read' => FileRead(
        node: map['node']! as String,
        message: map['message'] as String?,
        at: at,
      ),
      _ => FileEdit(
        node: map['node']! as String,
        from: n('from'),
        to: n('to'),
        added: n('added') ?? 0,
        removed: n('removed') ?? 0,
        message: map['message'] as String?,
        at: at,
      ),
    };
  }

  final DateTime? at;

  Map<String, Object?> toMap();

  String? get _at => at?.toUtc().toIso8601String();
}

final class FileEdit extends FileEvent {
  const FileEdit({
    required this.node,
    this.from,
    this.to,
    this.added = 0,
    this.removed = 0,
    this.message,
    super.at,
  });

  final String node;

  /// O trecho achado no texto atual; nulo se não se acha mais.
  final int? from;
  final int? to;
  final int added;
  final int removed;

  /// A chave da mensagem no chat, para "Ver turno na conversa".
  final String? message;

  @override
  Map<String, Object?> toMap() => {
    'kind': 'edit',
    'node': node,
    'at': ?_at,
    'from': ?from,
    'to': ?to,
    'added': added,
    'removed': removed,
    'message': ?message,
  };
}

final class FileRead extends FileEvent {
  const FileRead({required this.node, this.message, super.at});

  final String node;
  final String? message;

  @override
  Map<String, Object?> toMap() => {
    'kind': 'read',
    'node': node,
    'at': ?_at,
    'message': ?message,
  };
}

final class FileCommit extends FileEvent {
  const FileCommit({
    required this.sha,
    required this.author,
    required this.subject,
    this.mine = false,
    super.at,
  });

  final String sha;
  final String author;
  final bool mine;
  final String subject;

  @override
  Map<String, Object?> toMap() => {
    'kind': 'commit',
    'sha': sha,
    'author': author,
    'mine': mine,
    'at': ?_at,
    'subject': subject,
  };
}

/// A resposta do `file_syntax`: os trechos da versão [rev] da aba. Com
/// [from]..[to] (linhas 1-based, inclusas), só essas linhas vieram; sem eles,
/// o arquivo todo.
typedef FileSyntax = ({int rev, List<int>? spans, int? from, int? to});

/// O tópico `file/<bancada>/<caminho>`: o conteúdo no disco, quem escreveu
/// cada trecho, a trava e o histórico.
class FileDocument {
  const FileDocument({
    required this.path,
    this.exists = true,
    this.binary = false,
    this.tooLarge = false,
    this.text,
    this.version = '',
    this.language = 'plaintext',
    this.lines = const [],
    this.last,
    this.lockedBy,
    this.history = const [],
    this.syntax,
  });

  factory FileDocument.fromMap(Map<String, Object?> map) => FileDocument(
    path: map['path']! as String,
    exists: map['exists'] as bool? ?? true,
    binary: map['binary'] as bool? ?? false,
    tooLarge: map['too_large'] as bool? ?? false,
    text: map['text'] as String?,
    version: map['version'] as String? ?? '',
    language: map['language'] as String? ?? 'plaintext',
    lines: [
      for (final l in map['lines'] as List<Object?>? ?? const [])
        LineSpan.fromMap(l! as Map<String, Object?>),
    ],
    last: switch (map['last']) {
      final Map<String, Object?> m => FileTouch.fromMap(m),
      _ => null,
    },
    lockedBy: map['locked_by'] as String?,
    history: [
      for (final h in map['history'] as List<Object?>? ?? const [])
        FileEvent.fromMap(h! as Map<String, Object?>),
    ],
    syntax: syntaxSpans(map['syntax']),
  );

  /// Os trechos de `{"spans": [...]}`; nulo sem gramática.
  static List<int>? syntaxSpans(Object? raw) => switch (raw) {
    {'spans': final List<Object?> spans} => [
      for (final n in spans) (n! as num).toInt(),
    ],
    _ => null,
  };

  final String path;
  final bool exists;
  final bool binary;
  final bool tooLarge;
  final String? text;
  final String version;
  final String language;
  final List<LineSpan> lines;
  final FileTouch? last;
  final String? lockedBy;
  final List<FileEvent> history;

  /// As cores do [text] pelo tree-sitter (decisão 96), na lista plana do
  /// contrato; nulo quando não há gramática e a tela pinta pelo realce local.
  final List<int>? syntax;

  /// O mesmo arquivo depois de a UI gravar [newText] na versão [newVersion]
  /// (até o core mandar o resto de novo).
  FileDocument saved(String newText, String newVersion) => FileDocument(
    path: path,
    text: newText,
    version: newVersion,
    language: language,
    lines: lines,
    last: last,
    lockedBy: lockedBy,
    history: history,
    // As do texto anterior: dizem que há gramática até o core mandar as novas.
    syntax: syntax,
  );

  /// O agente que escreveu a linha [line] (1-based), se algum.
  String? authorOf(int line) {
    for (final s in lines) {
      if (s.contains(line)) return s.node;
      if (s.from > line) return null;
    }
    return null;
  }

  Map<String, Object?> toMap() => {
    'path': path,
    'exists': exists,
    'binary': binary,
    'too_large': tooLarge,
    'text': ?text,
    'version': version,
    'language': language,
    'lines': [for (final l in lines) l.toMap()],
    'last': last?.toMap(),
    'locked_by': lockedBy,
    'history': [for (final h in history) h.toMap()],
    'syntax': switch (syntax) {
      final spans? => {'spans': spans},
      null => null,
    },
  };
}
