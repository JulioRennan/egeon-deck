import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/organization_feed.dart';
import '../../../../core/domain/entities/organization.dart';
import '../entities/bench_template.dart';
import '../entities/new_bench.dart';
import '../entities/project_choice.dart';
import '../entities/removal_plan.dart';
import '../entities/template_plan.dart';
import '../entities/worktree_info.dart';
import '../entities/worktree_plan.dart';
import '../entities/worktree_source.dart';
import '../errors/workbench_error.dart';
import 'workbench_repository.dart';

/// Os gestos sobre uma bancada, pelo core Rust. Número de agentes e regras
/// já vêm na bancada do tópico `workspaces`: não há consulta a fazer.
class SocketWorkbenchRepository implements WorkbenchRepository {
  const SocketWorkbenchRepository(this._feed);

  final OrganizationFeed _feed;

  /// Recusa e queda do socket viram [WorkbenchError].
  Future<EgeonMessage> _command(String cmd, [EgeonMessage args = const {}]) =>
      _feed
          .command(cmd, args)
          .failingAs(
            refused: WorkbenchRefused.new,
            offline: WorkbenchOffline.new,
          );

  OrgBench _bench(String id) {
    final bench = _feed.last?.bench(id);
    if (bench == null) throw WorkbenchRefused("bancada desconhecida '$id'");
    return bench;
  }

  @override
  Future<void> rename(String id, String name) =>
      _command('set_workbench', {'workbench': id, 'name': name});

  @override
  Future<void> autoName(String id, {required bool on}) =>
      _command('set_workbench', {'workbench': id, 'auto_name': on});

  @override
  Future<void> recolor(String id, String color) =>
      _command('set_workbench', {'workbench': id, 'color': color});

  @override
  Future<int> agentCount(String id) async => _bench(id).agents;

  @override
  Future<void> clear(String id) =>
      _command('clear_workbench', {'workbench': id});

  @override
  Future<void> resetClock(String id) =>
      _command('reset_clock', {'workbench': id});

  @override
  Future<String> rules(String id) async => _bench(id).rules ?? '';

  /// Texto vazio (ou só espaços) apaga as regras: o core quer `null`.
  @override
  Future<void> setRules(String id, String rules) => _command(
    'set_workbench_rules',
    {'workbench': id, 'rules': rules.trim().isEmpty ? null : rules},
  );

  @override
  Future<RemovalPlan> planRemoval(String id) async => RemovalPlan.fromMap(
    await _command('plan_remove_workbench', {'workbench': id}),
  );

  @override
  Future<List<String>> removalLosses(String id) async {
    final reply = await _command('removal_losses', {'workbench': id});
    return [
      for (final line in reply['losses'] as List<Object?>? ?? const [])
        line! as String,
    ];
  }

  @override
  Future<void> remove(String id, {bool deleteWorktrees = false}) => _command(
    'remove_workbench',
    {'workbench': id, 'worktrees': deleteWorktrees},
  );

  @override
  Future<List<BenchTemplate>> templates() async {
    final reply = await _command('templates');
    return [
      for (final raw in reply['templates'] as List<Object?>? ?? const [])
        BenchTemplate.fromMap(raw! as Map<String, Object?>),
    ];
  }

  @override
  Future<List<ProjectGroup>> projectGroups() async => [
    for (final w in _feed.last?.workspaces ?? const <OrgWorkspace>[])
      ProjectGroup.fromOrg(w),
  ];

  @override
  Future<String> create({
    required String path,
    String? project,
    String? name,
    String? template,
  }) async {
    final reply = await _command('create_workbench', {
      'path': path,
      'project': ?project,
      'name': ?name,
      'template': ?template,
    });
    return reply['workbench']! as String;
  }

  @override
  Future<NewBenchInfo> newBenchInfo(String project) async =>
      NewBenchInfo.fromMap(
        await _command('new_bench_info', {'project': project}),
      );

  @override
  Future<NewBenchBranch> newBenchBranch(String project, String branch) async =>
      NewBenchBranch.fromMap(
        await _command('new_bench_branch', {
          'project': project,
          'branch': branch,
        }),
      );

  /// A recusa daqui traz, além do texto, o repositório e o que foi desfeito.
  @override
  Future<String> createInWorktree(NewBenchRequest request) async {
    try {
      final reply = await _feed.command('new_bench', request.toMap());
      return reply['workbench']! as String;
    } on EgeonCommandError catch (error) {
      final failure = error.reply['failure'];
      throw failure is Map<String, Object?>
          ? NewBenchRefused(error.message, NewBenchFailure.fromMap(failure))
          : WorkbenchRefused(error.message);
    } on EgeonDisconnected {
      throw const WorkbenchOffline();
    }
  }

  @override
  Future<WorktreeInfo> worktreeInfo(WorktreeSource source) async =>
      WorktreeInfo.fromMap(await _command('worktree_info', source.toMap()));

  @override
  Future<WorktreePlan> worktreePlan(
    WorktreeSource source,
    String branch,
  ) async => WorktreePlan.fromMap(
    await _command('worktree_plan', {...source.toMap(), 'branch': branch}),
  );

  @override
  Future<WorktreeCreated> createWorktree(
    WorktreeSource source,
    String branch, {
    WorktreeDestination destination = WorktreeDestination.newWorkbench,
    Map<String, String> nodes = const {},
    Map<String, String> repos = const {},
  }) async => WorktreeCreated.fromMap(
    await _command('worktree', {
      ...source.toMap(),
      'branch': branch,
      'destination': destination.wire,
      if (nodes.isNotEmpty) 'nodes': nodes,
      if (repos.isNotEmpty) 'repos': repos,
    }),
  );

  @override
  Future<TemplatePlan> planTemplate(String id) async => TemplatePlan.fromMap(
    await _command('save_template', {'workbench': id, 'dry_run': true}),
  );

  @override
  Future<String> saveTemplate(String id) async {
    final reply = await _command('save_template', {'workbench': id});
    return reply['template']! as String;
  }
}
