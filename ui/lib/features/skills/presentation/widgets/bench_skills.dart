import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';

/// O quadro da bancada separado como a janela o mostra: o que vale para todos
/// os agentes, em três grupos, e o que é só de cada um.
class BenchSkills {
  BenchSkills(this.board)
    : added = board.workbench.linked,
      // Global que também foi adicionada à bancada fica em "Adicionadas aqui":
      // enquanto estiver lá, desligá-la como global não a tira.
      globals = [
        for (final s in board.library)
          if (s.editable &&
              s.global &&
              !board.workbench.linked.contains(s.name))
            s.name,
      ],
      installed = _named(board, SkillSource.imported),
      project = _named(board, SkillSource.repo);

  static List<String> _named(SkillsBoard board, SkillSource source) => {
    for (final s in board.library)
      // Nome repetido fica com a que o quadro acha primeiro.
      if (s.source == source && board.skill(s.name)?.source == source) s.name,
  }.toList();

  final SkillsBoard board;
  final List<String> added;
  final List<String> globals;

  /// As que já estavam na pasta de config do CLI.
  final List<String> installed;

  /// As do `.claude/skills` do projeto.
  final List<String> project;

  /// As que o CLI carrega sozinho, sem passar pelo Egeon.
  List<String> get outside => [...installed, ...project];

  bool offHere(String name) =>
      !added.contains(name) && board.workbench.off.contains(name);

  /// As só do agente.
  List<String> own(NodeSkills node) => [
    for (final name in node.links.linked)
      if (!added.contains(name)) name,
  ];

  /// As de todos que chegam ao agente, com o que ele desligou para si.
  List<({String name, bool on})> inherited(NodeSkills node) {
    final mine = own(node);
    return [
      for (final name in [...added, ...globals, ...outside])
        if (!offHere(name) && !mine.contains(name))
          if (!outside.contains(name) || _reaches(node, name))
            (name: name, on: !node.links.off.contains(name)),
    ];
  }

  /// Dessas, as já instaladas no CLI, que o agente resume.
  List<({String name, bool on})> inheritedInstalled(NodeSkills node) => [
    for (final s in inherited(node))
      if (installed.contains(s.name)) s,
  ];

  /// Uma de fora só chega ao agente cujo CLI a carrega.
  bool _reaches(NodeSkills node, String name) =>
      node.links.off.contains(name) ||
      node.effective.any((e) => e.name == name);

  /// As que valem em algum lugar da bancada, para a fileira do painel.
  List<String> get inUse => {
    ...added,
    for (final n in board.nodes) ...own(n),
    for (final name in [...globals, ...outside])
      if (!offHere(name)) name,
  }.toList();

  /// Os agentes que têm a skill só para si.
  List<String> owners(String name) => [
    for (final n in board.nodes)
      if (own(n).contains(name)) n.node,
  ];

  /// O que dá para trazer da biblioteca para todos ou, com [node], para ele:
  /// primeiro as que algum agente já tem.
  List<SkillEntry> addable({String? node}) {
    final mine = switch (node == null ? null : board.node(node)) {
      final n? => own(n),
      null => const <String>[],
    };
    final free = [
      for (final s in board.library)
        if (s.editable &&
            !s.global &&
            !added.contains(s.name) &&
            !mine.contains(s.name))
          s,
    ];
    return [
      ...free.where((s) => owners(s.name).isNotEmpty),
      ...free.where((s) => owners(s.name).isEmpty),
    ];
  }

  /// Quando a mudança desta skill chega ao agente; nulo, já chegou.
  SkillWait? waiting(NodeSkills node, String name) =>
      node.restart.contains(name)
      ? SkillWait.restart
      : !node.pending.contains(name)
      ? null
      : node.delivery == SkillDelivery.live
      ? SkillWait.message
      : SkillWait.restart;
}

/// O que falta para o agente receber uma mudança.
enum SkillWait {
  message('Vale na próxima mensagem do agente'),
  restart('Vale quando reiniciar o terminal');

  const SkillWait(this.label);

  final String label;
}
