import '../entities/bench_template.dart';
import '../entities/new_bench.dart';
import '../entities/project_choice.dart';
import '../entities/removal_plan.dart';
import '../entities/template_plan.dart';
import '../entities/worktree_info.dart';
import '../entities/worktree_plan.dart';
import '../entities/worktree_source.dart';
import '../errors/workbench_error.dart';

/// Os gestos sobre uma bancada que já existe. Quem decide se vale (nome livre,
/// terminais, worktrees) é o core Rust; recusa chega como `CommandFailed`.
abstract interface class WorkbenchRepository {
  Future<void> rename(String id, String name);

  /// Liga ou desliga o nome automático; ligar já pede um nome.
  Future<void> autoName(String id, {required bool on});

  Future<void> recolor(String id, String color);

  /// Quantos agentes o "limpar" vai atingir, para a confirmação dizer.
  Future<int> agentCount(String id);

  Future<void> clear(String id);

  /// "Zerar cronômetro": o tempo da bancada volta a zero.
  Future<void> resetClock(String id);

  Future<String> rules(String id);

  Future<void> setRules(String id, String rules);

  Future<RemovalPlan> planRemoval(String id);

  /// O texto da 2ª confirmação: o trabalho não commitado que apagar as
  /// worktrees da bancada leva. Vazio, não há o que perguntar. A bancada fica
  /// com a cortina enquanto o core confere.
  Future<List<String>> removalLosses(String id);

  Future<void> remove(String id, {bool deleteWorktrees = false});

  /// Os templates de bancada que se oferecem ao criar uma.
  Future<List<BenchTemplate>> templates();

  /// Os projetos de cada workspace, na ordem da barra lateral.
  Future<List<ProjectGroup>> projectGroups();

  /// Cria a bancada em [path], abre-a e devolve o id. Sem [name], quem a nomeia
  /// é o core.
  Future<String> create({
    required String path,
    String? project,
    String? name,
    String? template,
  });

  /// O que a janela da bancada nova mostra no passo da worktree.
  Future<NewBenchInfo> newBenchInfo(String project);

  /// Se a [branch] escrita nela serve para o projeto.
  Future<NewBenchBranch> newBenchBranch(String project, String branch);

  /// Cria a bancada numa worktree nova de cada repositório do projeto e devolve
  /// o id. É tudo ou nada: recusada por um deles, sai [NewBenchRefused].
  Future<String> createInWorktree(NewBenchRequest request);

  /// O que o formulário de worktree mostra ao abrir.
  Future<WorktreeInfo> worktreeInfo(WorktreeSource source);

  /// O veredito para a branch escrita, sem criar nada.
  Future<WorktreePlan> worktreePlan(WorktreeSource source, String branch);

  /// Cria a worktree; devolve a bancada que a tem. [nodes] leva a branch de
  /// cada terminal que difere da da bancada (vazia, fica onde está); [repos],
  /// a de cada repositório de um multi-projeto.
  Future<WorktreeCreated> createWorktree(
    WorktreeSource source,
    String branch, {
    WorktreeDestination destination = WorktreeDestination.newWorkbench,
    Map<String, String> nodes = const {},
    Map<String, String> repos = const {},
  });

  /// O que atualizar o template de que a bancada nasceu vai gravar, sem gravar.
  Future<TemplatePlan> planTemplate(String id);

  /// Regrava com o canvas o template de origem; devolve o nome dele.
  Future<String> saveTemplate(String id);
}
