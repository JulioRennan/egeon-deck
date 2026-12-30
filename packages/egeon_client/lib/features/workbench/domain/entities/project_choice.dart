import '../../../../core/domain/entities/organization.dart';

/// Um projeto como a janela da bancada nova o oferece: um recorte da
/// organização que o core manda, por isso sem `fromMap` próprio.
class ProjectChoice {
  const ProjectChoice({
    required this.id,
    required this.name,
    required this.path,
    this.exists = true,
    this.isMulti = false,
    this.stored = false,
    this.benches = 0,
  });

  factory ProjectChoice.fromOrg(OrgProject project) => ProjectChoice(
    id: project.id,
    name: project.name,
    path: project.path,
    exists: project.exists,
    isMulti: project.isMulti,
    stored: project.stored,
    benches: project.benches.length,
  );

  final String id;
  final String name;
  final String path;

  /// A pasta do projeto existe no disco.
  final bool exists;

  /// Multi-projeto: a bancada dele só nasce em worktree (ADR-065).
  final bool isMulti;

  /// Guardado na gaveta do workspace.
  final bool stored;

  /// Quantas bancadas ele já tem.
  final int benches;
}

/// Os projetos de um workspace, na ordem em que o core os manda.
class ProjectGroup {
  const ProjectGroup({
    required this.workspaceId,
    required this.workspaceName,
    required this.projects,
    this.icon,
  });

  factory ProjectGroup.fromOrg(OrgWorkspace workspace) => ProjectGroup(
    workspaceId: workspace.id,
    workspaceName: workspace.name,
    icon: workspace.icon,
    projects: [for (final p in workspace.projects) ProjectChoice.fromOrg(p)],
  );

  final String workspaceId;
  final String workspaceName;

  /// A foto do workspace; sem ela, vale a inicial do nome.
  final String? icon;
  final List<ProjectChoice> projects;

  /// O grupo só com o que se oferece para [query], sem diferenciar maiúsculas:
  /// o nome do projeto ou o do workspace (que traz todos os dele). Sem busca,
  /// os guardados na gaveta ficam de fora. `null`, não sobra nada.
  ProjectGroup? matching(String query) {
    final q = query.trim().toLowerCase();
    final all = q.isNotEmpty && workspaceName.toLowerCase().contains(q);
    final kept = [
      for (final p in projects)
        if (q.isEmpty ? !p.stored : all || p.name.toLowerCase().contains(q)) p,
    ];
    if (kept.isEmpty) return null;
    return ProjectGroup(
      workspaceId: workspaceId,
      workspaceName: workspaceName,
      icon: icon,
      projects: kept,
    );
  }
}
