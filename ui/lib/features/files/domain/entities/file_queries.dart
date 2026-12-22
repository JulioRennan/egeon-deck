/// Uma entrada de pasta (`files_list`).
class FileEntry {
  const FileEntry({required this.name, required this.dir});

  factory FileEntry.fromMap(Map<String, Object?> map) => FileEntry(
    name: map['name']! as String,
    dir: map['dir'] as bool? ?? false,
  );

  final String name;
  final bool dir;

  Map<String, Object?> toMap() => {'name': name, 'dir': dir};
}

/// Um arquivo achado pelo nome (`files_find`, o ⌘P); [hits] são os índices
/// (em caracteres) do caminho que casaram.
class FoundFile {
  const FoundFile({required this.path, this.hits = const []});

  factory FoundFile.fromMap(Map<String, Object?> map) => FoundFile(
    path: map['path']! as String,
    hits: [
      for (final h in map['hits'] as List<Object?>? ?? const [])
        (h! as num).toInt(),
    ],
  );

  final String path;
  final List<int> hits;

  Map<String, Object?> toMap() => {'path': path, 'hits': hits};
}

/// Uma linha achada no conteúdo (`files_search`, o ⌘⇧F).
class SearchMatch {
  const SearchMatch({
    required this.path,
    required this.line,
    required this.column,
    required this.text,
  });

  factory SearchMatch.fromMap(Map<String, Object?> map) => SearchMatch(
    path: map['path']! as String,
    line: (map['line']! as num).toInt(),
    column: (map['column'] as num?)?.toInt() ?? 1,
    text: map['text'] as String? ?? '',
  );

  final String path;
  final int line;
  final int column;
  final String text;

  Map<String, Object?> toMap() => {
    'path': path,
    'line': line,
    'column': column,
    'text': text,
  };
}

class SearchResults {
  const SearchResults({this.matches = const [], this.truncated = false});

  factory SearchResults.fromMap(Map<String, Object?> map) => SearchResults(
    matches: [
      for (final m in map['matches'] as List<Object?>? ?? const [])
        SearchMatch.fromMap(m! as Map<String, Object?>),
    ],
    truncated: map['truncated'] as bool? ?? false,
  );

  final List<SearchMatch> matches;
  final bool truncated;
}

enum SymbolKind { function, class_, type, const_, method }

/// Um símbolo de topo do arquivo (`file_symbols`, o `#` do ⌘P).
class FileSymbol {
  const FileSymbol({
    required this.name,
    required this.kind,
    required this.line,
  });

  factory FileSymbol.fromMap(Map<String, Object?> map) => FileSymbol(
    name: map['name']! as String,
    kind: switch (map['kind']) {
      'class' => SymbolKind.class_,
      'type' => SymbolKind.type,
      'const' => SymbolKind.const_,
      'method' => SymbolKind.method,
      _ => SymbolKind.function,
    },
    line: (map['line']! as num).toInt(),
  );

  final String name;
  final SymbolKind kind;
  final int line;

  String get kindWire => switch (kind) {
    SymbolKind.class_ => 'class',
    SymbolKind.const_ => 'const',
    final k => k.name,
  };

  Map<String, Object?> toMap() => {
    'name': name,
    'kind': kindWire,
    'line': line,
  };
}
