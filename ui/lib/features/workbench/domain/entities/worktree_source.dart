/// De onde a worktree parte: a bancada que se duplica, ou um terminal só dela.
/// O core resolve o repositório (e se é multi-projeto).
class WorktreeSource {
  const WorktreeSource.bench(this.benchId) : nodeId = null;

  /// Um terminal só da bancada (o `NodeWorktreePlanner` do Swift): o
  /// repositório é o da pasta em que ele abre, e só ele é reapontado.
  const WorktreeSource.node(this.benchId, String this.nodeId);

  final String benchId;
  final String? nodeId;

  Map<String, Object?> toMap() => {'workbench': benchId, 'node': ?nodeId};
}

/// A resposta de criar: a bancada que tem a worktree e, em multi-projeto, os
/// repositórios que recusaram (com o motivo de cada um).
class WorktreeCreated {
  const WorktreeCreated({required this.workbench, this.failed = const []});

  factory WorktreeCreated.fromMap(Map<String, Object?> map) => WorktreeCreated(
    workbench: map['workbench'] as String? ?? '',
    failed: [
      for (final line in map['failed'] as List<Object?>? ?? const [])
        line! as String,
    ],
  );

  final String workbench;
  final List<String> failed;
}
