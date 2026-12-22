/// O que o passo da worktree da janela "Nova bancada" mostra ao abrir. Sem
/// [repos], o projeto não é git e a bancada só abre na pasta dele.
class NewBenchInfo {
  const NewBenchInfo({
    required this.suggestedBranch,
    this.folder = '',
    this.here = 0,
    this.bases = const [],
    this.base,
    this.repos = const [],
    this.skipped = const [],
  });

  factory NewBenchInfo.fromMap(Map<String, Object?> map) => NewBenchInfo(
    suggestedBranch: map['suggested_branch'] as String? ?? '',
    folder: map['folder'] as String? ?? '',
    here: (map['here'] as num?)?.toInt() ?? 0,
    bases: _strings(map['bases']),
    base: map['base'] as String?,
    repos: [
      for (final raw in map['repos'] as List<Object?>? ?? const [])
        NewBenchRepo.fromMap(raw! as Map<String, Object?>),
    ],
    skipped: _strings(map['skipped']),
  );

  /// Uma branch que nenhum repositório do projeto tem.
  final String suggestedBranch;

  /// A pasta do projeto; num multi-projeto, a que contém os repositórios.
  final String folder;

  /// Quantas bancadas já trabalham na pasta do projeto, sem worktree.
  final int here;

  /// De onde a branch pode sair: as que todos os repositórios têm.
  final List<String> bases;

  /// A branch em que todos estão; nula, cada um está numa.
  final String? base;
  final List<NewBenchRepo> repos;

  /// Pastas de um multi-projeto que não são repositório.
  final List<String> skipped;

  bool get isGit => repos.isNotEmpty;
}

class NewBenchRepo {
  const NewBenchRepo({
    required this.name,
    required this.branch,
    this.modified = 0,
  });

  factory NewBenchRepo.fromMap(Map<String, Object?> map) => NewBenchRepo(
    name: map['name']! as String,
    branch: map['branch'] as String? ?? '',
    modified: (map['modified'] as num?)?.toInt() ?? 0,
  );

  final String name;

  /// A branch em que a pasta do projeto está.
  final String branch;

  /// Arquivos alterados sem commit, que não vão para a worktree.
  final int modified;
}

/// O que o core diz da branch escrita.
class NewBenchBranch {
  const NewBenchBranch({
    this.invalid = false,
    this.exists = const [],
    this.reopens = const [],
    this.inUse = const [],
    this.clash,
    this.available,
  });

  factory NewBenchBranch.fromMap(Map<String, Object?> map) => NewBenchBranch(
    invalid: map['invalid'] as bool? ?? false,
    exists: _strings(map['exists']),
    reopens: [
      for (final item in map['reopens'] as List<Object?>? ?? const [])
        if (item is Map<String, Object?>) NewBenchReopen.fromMap(item),
    ],
    inUse: _strings(map['in_use']),
    clash: map['clash'] as String?,
    available: map['available'] as String?,
  );

  /// O git não aceita este nome.
  final bool invalid;

  /// Os repositórios que já têm a branch, livre: a worktree abre nela.
  final List<String> exists;

  /// Os que já têm uma worktree dela sem bancada nenhuma: a bancada abre nela.
  final List<NewBenchReopen> reopens;

  /// Os que a têm em uso, por uma bancada ou na pasta do projeto.
  final List<String> inUse;

  /// A branch que só difere em maiúsculas da escrita, e impede de criá-la.
  final String? clash;

  /// Um nome parecido que está livre em todos.
  final String? available;
}

/// A worktree de uma branch que ficou no disco.
class NewBenchReopen {
  const NewBenchReopen({required this.repo, required this.path});

  factory NewBenchReopen.fromMap(Map<String, Object?> map) => NewBenchReopen(
    repo: map['repo'] as String? ?? '',
    path: map['path'] as String? ?? '',
  );

  final String repo;
  final String path;
}

/// O que a janela pede para criar numa worktree.
class NewBenchRequest {
  const NewBenchRequest({
    required this.project,
    required this.branch,
    this.base,
    this.name,
    this.template,
  });

  final String project;
  final String branch;

  /// Nula, cada repositório parte da branch em que está.
  final String? base;
  final String? name;
  final String? template;

  Map<String, Object?> toMap() => {
    'project': project,
    'branch': branch,
    'base': ?base,
    'name': ?name,
    'template': ?template,
  };
}

/// O repositório que recusou a worktree e o que foi feito das outras.
class NewBenchFailure {
  const NewBenchFailure({
    required this.repo,
    required this.output,
    this.undone = const [],
    this.left = const [],
  });

  factory NewBenchFailure.fromMap(Map<String, Object?> map) => NewBenchFailure(
    repo: map['repo'] as String? ?? '',
    output: map['output'] as String? ?? '',
    undone: _strings(map['undone']),
    left: _strings(map['left']),
  );

  final String repo;

  /// O motivo, no texto do git.
  final String output;

  /// Os repositórios cuja worktree já existia e foi desfeita.
  final List<String> undone;

  /// O que não deu para desfazer, uma linha por pasta que ficou no disco.
  final List<String> left;
}

List<String> _strings(Object? raw) => [
  for (final item in raw as List<Object?>? ?? const []) item! as String,
];
