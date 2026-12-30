import 'editor_layout.dart';

/// A letra do `git status` de um arquivo.
enum GitMark {
  modified('M'),
  added('A'),
  deleted('D'),
  renamed('R'),
  conflict('C');

  const GitMark(this.letter);

  final String letter;

  static GitMark? fromLetter(Object? raw) {
    for (final m in values) {
      if (m.letter == raw) return m;
    }
    return null;
  }
}

/// Um arquivo que um agente editou e ainda está pendente no git.
class ChangedFile {
  const ChangedFile({
    required this.path,
    this.added = 0,
    this.removed = 0,
    this.at,
  });

  factory ChangedFile.fromMap(Map<String, Object?> map) => ChangedFile(
    path: map['path']! as String,
    added: (map['added'] as num?)?.toInt() ?? 0,
    removed: (map['removed'] as num?)?.toInt() ?? 0,
    at: DateTime.tryParse(map['at'] as String? ?? ''),
  );

  final String path;
  final int added;
  final int removed;
  final DateTime? at;

  Map<String, Object?> toMap() => {
    'path': path,
    'added': added,
    'removed': removed,
    'at': ?at?.toUtc().toIso8601String(),
  };
}

/// As mudanças pendentes de um agente, a mais recente primeiro.
class AgentChanges {
  const AgentChanges({required this.node, this.files = const []});

  factory AgentChanges.fromMap(Map<String, Object?> map) => AgentChanges(
    node: map['node']! as String,
    files: [
      for (final f in map['files'] as List<Object?>? ?? const [])
        ChangedFile.fromMap(f! as Map<String, Object?>),
    ],
  );

  final String node;
  final List<ChangedFile> files;

  Map<String, Object?> toMap() => {
    'node': node,
    'files': [for (final f in files) f.toMap()],
  };
}

/// Um agente que só leu arquivos na conversa atual.
class AgentReads {
  const AgentReads({required this.node, this.files = const []});

  factory AgentReads.fromMap(Map<String, Object?> map) => AgentReads(
    node: map['node']! as String,
    files: [
      for (final f in map['files'] as List<Object?>? ?? const []) f! as String,
    ],
  );

  final String node;
  final List<String> files;

  Map<String, Object?> toMap() => {'node': node, 'files': files};
}

/// O perfil persistente de `web-profiles.json` que a prévia web usa (o
/// padrão do app, o mesmo dos nós web): o login do claude.ai e do Figma vale
/// nos dois.
class WebProfile {
  const WebProfile({required this.name, required this.id});

  factory WebProfile.fromMap(Map<String, Object?> map) =>
      WebProfile(name: map['name'] as String? ?? '', id: map['id'] as String);

  final String name;

  /// O UUID do armazenamento do navegador.
  final String id;

  Map<String, Object?> toMap() => {'name': name, 'id': id};
}

/// O tópico `files/<bancada>`: git, atividade dos agentes e o grupo de
/// editores, inteiro a cada mudança.
class FilesBoard {
  const FilesBoard({
    this.root = '',
    this.branch,
    this.status = const {},
    this.changes = const [],
    this.readOnly = const [],
    this.touched = const {},
    this.agents = const [],
    this.webProfile,
    this.layout = const EditorLayout(),
  });

  factory FilesBoard.fromMap(Map<String, Object?> map) => FilesBoard(
    root: map['root'] as String? ?? '',
    branch: map['branch'] as String?,
    status: {
      for (final e
          in (map['status'] as Map<String, Object?>? ?? const {}).entries)
        e.key: ?GitMark.fromLetter(e.value),
    },
    changes: [
      for (final c in map['changes'] as List<Object?>? ?? const [])
        AgentChanges.fromMap(c! as Map<String, Object?>),
    ],
    readOnly: [
      for (final r in map['read_only'] as List<Object?>? ?? const [])
        AgentReads.fromMap(r! as Map<String, Object?>),
    ],
    touched: {
      for (final e
          in (map['touched'] as Map<String, Object?>? ?? const {}).entries)
        e.key: [for (final n in e.value! as List<Object?>) n! as String],
    },
    agents: [
      for (final a in map['agents'] as List<Object?>? ?? const [])
        if (a case final String id) id,
    ],
    webProfile: switch (map['web_profile']) {
      final Map<String, Object?> p when p['id'] is String => WebProfile.fromMap(
        p,
      ),
      _ => null,
    },
    layout: EditorLayout.fromMap(map['layout'] as Map<String, Object?>?),
  );

  final String root;
  final String? branch;
  final Map<String, GitMark> status;
  final List<AgentChanges> changes;
  final List<AgentReads> readOnly;
  final Map<String, List<String>> touched;
  final EditorLayout layout;

  /// Os nós de agente da bancada, na ordem do canvas, vivos ou não: os
  /// destinos da revisão e do "Mandar para" (a UI não monta essa lista).
  final List<String> agents;

  /// O perfil da prévia web; nulo num core que ainda não o manda.
  final WebProfile? webProfile;

  /// Quantos arquivos têm mudança pendente de algum agente (o contador do
  /// trilho).
  int get changeCount =>
      {for (final c in changes) ...c.files.map((f) => f.path)}.length;

  /// A mudança pendente mais recente de [path], de qualquer agente.
  ({String node, ChangedFile file})? changeOf(String path) {
    for (final c in changes) {
      for (final f in c.files) {
        if (f.path == path) return (node: c.node, file: f);
      }
    }
    return null;
  }

  /// A letra do git de [path], arquivo ou pasta: a dele ou, dentro de pasta
  /// nova fora do git (uma chave só, terminada em `/`), a da pasta mais
  /// próxima com chave.
  GitMark? markOf(String path) {
    if (status.isEmpty) return null;
    if (status[path] ?? status['$path/'] case final own?) return own;
    for (
      var cut = path.lastIndexOf('/');
      cut > 0;
      cut = path.lastIndexOf('/', cut - 1)
    ) {
      if (status[path.substring(0, cut + 1)] case final mark?) return mark;
    }
    return null;
  }

  /// Se [node] editou ou leu [path] na conversa atual.
  bool touchedBy(String path, String node) =>
      touched[path]?.contains(node) ?? false;

  /// O mesmo quadro com outro grupo de editores (a UI muda o layout e o
  /// core devolve igual).
  /// [path] relativo à raiz, com `/`; `null` se fica fora dela. Os passos
  /// do chat trazem o caminho absoluto.
  String? relative(String path) {
    if (root.isEmpty) return null;
    final base = root.endsWith('/') ? root : '$root/';
    if (!path.startsWith(base)) return null;
    final rest = path.substring(base.length);
    return rest.isEmpty ? null : rest;
  }

  /// O que [node] mudou em [path] nesta conversa.
  ChangedFile? changeBy(String node, String path) {
    for (final agent in changes) {
      if (agent.node != node) continue;
      for (final f in agent.files) {
        if (f.path == path) return f;
      }
    }
    return null;
  }

  FilesBoard withLayout(EditorLayout next) => FilesBoard(
    root: root,
    branch: branch,
    status: status,
    changes: changes,
    readOnly: readOnly,
    touched: touched,
    agents: agents,
    webProfile: webProfile,
    layout: next,
  );

  Map<String, Object?> toMap() => {
    'root': root,
    'branch': branch,
    'status': {for (final e in status.entries) e.key: e.value.letter},
    'changes': [for (final c in changes) c.toMap()],
    'read_only': [for (final r in readOnly) r.toMap()],
    'touched': touched,
    'agents': agents,
    'web_profile': ?webProfile?.toMap(),
    'layout': layout.toMap(),
  };
}
