import '../entities/bench_template.dart';
import '../entities/new_bench.dart';
import '../entities/project_choice.dart';
import '../entities/worktree_info.dart';
import '../entities/worktree_plan.dart';
import '../entities/worktree_source.dart';
import '../repository/workbench_repository.dart';

/// O que a janela da bancada nova pergunta e os dois jeitos de criar.
class NewBenchActions {
  const NewBenchActions(this._repository);

  final WorkbenchRepository _repository;

  Future<List<ProjectGroup>> groups() => _repository.projectGroups();

  Future<List<BenchTemplate>> templates() => _repository.templates();

  Future<NewBenchInfo> info(String project) =>
      _repository.newBenchInfo(project);

  Future<NewBenchBranch> branch(String project, String branch) =>
      _repository.newBenchBranch(project, branch);

  /// Na pasta do projeto, nas branches de agora.
  Future<void> inFolder(
    ProjectChoice project, {
    String? name,
    String? template,
  }) => _repository.create(
    path: project.path,
    project: project.id,
    name: name,
    template: template,
  );

  Future<void> inWorktree(NewBenchRequest request) =>
      _repository.createInWorktree(request);
}

/// As duas perguntas e o gesto do formulário de worktree de uma bancada.
class WorktreeActions {
  const WorktreeActions(this._repository);

  final WorkbenchRepository _repository;

  Future<WorktreeInfo> info(WorktreeSource source) =>
      _repository.worktreeInfo(source);

  Future<WorktreePlan> plan(WorktreeSource source, String branch) =>
      _repository.worktreePlan(source, branch);

  Future<WorktreeCreated> create(
    WorktreeSource source,
    String branch, {
    WorktreeDestination destination = WorktreeDestination.newWorkbench,
    Map<String, String> nodes = const {},
    Map<String, String> repos = const {},
  }) => _repository.createWorktree(
    source,
    branch,
    destination: destination,
    nodes: nodes,
    repos: repos,
  );
}
