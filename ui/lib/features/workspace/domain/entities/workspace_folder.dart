/// O que o formulário de workspace mostra de uma pasta, lido pelo core.
class WorkspaceFolder {
  const WorkspaceFolder({
    required this.folder,
    required this.name,
    this.branch,
    this.exists = true,
    this.benches = 0,
  });

  factory WorkspaceFolder.fromMap(Map<String, Object?> map) => WorkspaceFolder(
    folder: map['folder']! as String,
    name: map['name']! as String,
    branch: map['branch'] as String?,
    exists: map['exists'] as bool? ?? true,
    benches: map['benches'] as int? ?? 0,
  );

  final String folder;

  /// O nome do projeto; numa pasta que ainda não é um, o que ele teria.
  final String name;

  /// A branch de agora, ou o commit quando não há branch. Nula: sem git.
  final String? branch;

  /// A pasta está no disco.
  final bool exists;
  final int benches;
}
