import 'files_board.dart';

/// O que comparar no `files_changes` (decisão 124).
sealed class ChangesRange {
  const ChangesRange();

  Map<String, Object?> toMap();
}

/// A pasta como está contra o último commit, com os arquivos novos.
final class PendingRange extends ChangesRange {
  const PendingRange();

  @override
  Map<String, Object?> toMap() => {'kind': 'pending'};
}

/// O que a branch tem a mais que a base dela, já commitado.
final class BranchRange extends ChangesRange {
  const BranchRange();

  @override
  Map<String, Object?> toMap() => {'kind': 'branch'};
}

final class CommitRange extends ChangesRange {
  const CommitRange(this.sha);

  final String sha;

  @override
  Map<String, Object?> toMap() => {'kind': 'commit', 'sha': sha};
}

/// Do começo do turno [from] ao fim do [to].
final class TurnsRange extends ChangesRange {
  const TurnsRange(this.from, this.to);

  final String from;
  final String to;

  @override
  Map<String, Object?> toMap() => {'kind': 'turns', 'from': from, 'to': to};
}

/// Um trecho do diff: onde começa em cada lado e as linhas, cada uma com o
/// sinal (` `, `+` ou `-`) na frente.
class DiffHunk {
  const DiffHunk({
    required this.old,
    required this.now,
    this.about = '',
    this.lines = const [],
  });

  factory DiffHunk.fromMap(Map<String, Object?> map) => DiffHunk(
    old: (map['old']! as num).toInt(),
    now: (map['new']! as num).toInt(),
    about: map['about'] as String? ?? '',
    lines: [for (final l in map['lines']! as List<Object?>) l! as String],
  );

  final int old;
  final int now;

  /// O contexto que o git acha (`fn main()`).
  final String about;
  final List<String> lines;

  Map<String, Object?> toMap() => {
    'old': old,
    'new': now,
    if (about.isNotEmpty) 'about': about,
    'lines': lines,
  };
}

/// Um arquivo do diff.
class ChangedPath {
  const ChangedPath({
    required this.path,
    required this.mark,
    this.from,
    this.added = 0,
    this.removed = 0,
    this.binary = false,
    this.truncated = false,
    this.hunks = const [],
  });

  factory ChangedPath.fromMap(Map<String, Object?> map) => ChangedPath(
    path: map['path']! as String,
    mark: GitMark.fromLetter(map['status']) ?? GitMark.modified,
    from: map['from'] as String?,
    added: (map['added'] as num?)?.toInt() ?? 0,
    removed: (map['removed'] as num?)?.toInt() ?? 0,
    binary: map['binary'] as bool? ?? false,
    truncated: map['truncated'] as bool? ?? false,
    hunks: [
      for (final h in map['hunks'] as List<Object?>? ?? const [])
        DiffHunk.fromMap(h! as Map<String, Object?>),
    ],
  );

  final String path;
  final GitMark mark;

  /// O nome de antes, no renomeado.
  final String? from;
  final int added;
  final int removed;
  final bool binary;

  /// O diff não coube inteiro.
  final bool truncated;
  final List<DiffHunk> hunks;

  Map<String, Object?> toMap() => {
    'path': path,
    'from': ?from,
    'status': mark.letter,
    'added': added,
    'removed': removed,
    if (binary) 'binary': true,
    if (truncated) 'truncated': true,
    'hunks': [for (final h in hunks) h.toMap()],
  };
}

class CommitEntry {
  const CommitEntry({
    required this.sha,
    required this.author,
    required this.subject,
    this.mine = false,
    this.at,
  });

  factory CommitEntry.fromMap(Map<String, Object?> map) => CommitEntry(
    sha: map['sha']! as String,
    author: map['author'] as String? ?? '',
    subject: map['subject'] as String? ?? '',
    mine: map['mine'] as bool? ?? false,
    at: DateTime.tryParse(map['at'] as String? ?? ''),
  );

  final String sha;
  final String author;
  final String subject;
  final bool mine;
  final DateTime? at;

  Map<String, Object?> toMap() => {
    'sha': sha,
    'author': author,
    'mine': mine,
    'at': at?.toIso8601String(),
    'subject': subject,
  };
}

/// Os commits da bancada: os que só a branch tem e os últimos de antes.
class CommitLog {
  const CommitLog({
    this.repo = true,
    this.branch,
    this.base,
    this.ahead = const [],
    this.before = const [],
  });

  factory CommitLog.fromMap(Map<String, Object?> map) {
    List<CommitEntry> list(String key) => [
      for (final c in map[key] as List<Object?>? ?? const [])
        CommitEntry.fromMap(c! as Map<String, Object?>),
    ];
    return CommitLog(
      repo: map['repo'] as bool? ?? false,
      branch: map['branch'] as String?,
      base: map['base'] as String?,
      ahead: list('ahead'),
      before: list('before'),
    );
  }

  final bool repo;
  final String? branch;

  /// De onde a branch saiu; nulo quando ela é a própria base.
  final String? base;
  final List<CommitEntry> ahead;
  final List<CommitEntry> before;

  Map<String, Object?> toMap() => {
    'repo': repo,
    'branch': branch,
    'base': base,
    'ahead': [for (final c in ahead) c.toMap()],
    'before': [for (final c in before) c.toMap()],
  };
}

/// Um turno de agente na progressão da bancada.
class TurnEntry {
  const TurnEntry({
    required this.id,
    required this.node,
    this.startedAt,
    this.endedAt,
    this.files,
    this.added = 0,
    this.removed = 0,
    this.prompt,
    this.together = const [],
  });

  factory TurnEntry.fromMap(Map<String, Object?> map) => TurnEntry(
    id: map['id']! as String,
    node: map['node']! as String,
    startedAt: DateTime.tryParse(map['started_at'] as String? ?? ''),
    endedAt: DateTime.tryParse(map['ended_at'] as String? ?? ''),
    files: (map['files'] as num?)?.toInt(),
    added: (map['added'] as num?)?.toInt() ?? 0,
    removed: (map['removed'] as num?)?.toInt() ?? 0,
    prompt: map['prompt'] as String?,
    together: [
      for (final n in map['together'] as List<Object?>? ?? const [])
        n! as String,
    ],
  );

  final String id;
  final String node;
  final DateTime? startedAt;
  final DateTime? endedAt;

  /// Quantos arquivos mudaram; nulo com o turno em curso.
  final int? files;
  final int added;
  final int removed;
  final String? prompt;

  /// Quem trabalhava na mesma pasta ao mesmo tempo: as mudanças deles entram
  /// no mesmo diff.
  final List<String> together;

  bool get running => files == null;

  Map<String, Object?> toMap() => {
    'id': id,
    'node': node,
    'started_at': startedAt?.toIso8601String(),
    'ended_at': endedAt?.toIso8601String(),
    'files': files,
    'added': added,
    'removed': removed,
    'prompt': prompt,
    'together': together,
  };
}

/// Os turnos, do mais novo ao mais velho. [repo] falso: a pasta não está no
/// git, e sem ele não há foto.
class TurnLog {
  const TurnLog({this.repo = true, this.turns = const []});

  factory TurnLog.fromMap(Map<String, Object?> map) => TurnLog(
    repo: map['repo'] as bool? ?? false,
    turns: [
      for (final t in map['turns'] as List<Object?>? ?? const [])
        TurnEntry.fromMap(t! as Map<String, Object?>),
    ],
  );

  final bool repo;
  final List<TurnEntry> turns;

  Map<String, Object?> toMap() => {
    'repo': repo,
    'turns': [for (final t in turns) t.toMap()],
  };
}
