import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_entry.dart';
import '../../domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import 'skills_bench_view.dart';

/// Uma linha da grade: a skill, de onde ela vem, e por agente se vale.
typedef _GridRow = ({
  String name,
  String kind,
  bool Function(String node) checked,
  void Function(String node, bool on) change,
});

/// A grade agentes × skills, de marcar para ligar: as do padrão, as por agente e as globais.
/// Na aba "Nesta bancada" do painel de skills.
class BenchSkillsGrid extends StatelessWidget {
  const BenchSkillsGrid({required this.board, this.matches = _all, super.key});

  final SkillsBoard board;

  /// A busca do cabeçalho: só as linhas que passam por ela.
  final bool Function(String name) matches;

  static bool _all(String _) => true;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<SkillsCubit>();
    final bench = BenchSkills(board);
    final agents = [for (final n in board.nodes) n.node];
    bool linked(String node, String name) =>
        board.node(node)?.links.linked.contains(name) ?? false;
    bool off(String node, String name) =>
        board.node(node)?.links.off.contains(name) ?? false;
    bool pending(String node, String name) =>
        board.node(node)?.pending.contains(name) ?? false;
    bool restart(String node, String name) =>
        board.node(node)?.restart.contains(name) ?? false;
    final all = <_GridRow>[
      for (final name in bench.shared)
        (
          name: name,
          kind: 'padrão',
          checked: (node) => !off(node, name),
          change: (node, on) =>
              unawaited(cubit.toggle(name, on: on, node: node)),
        ),
      for (final name in bench.perNode.keys)
        (
          name: name,
          kind: 'por agente',
          checked: (node) => linked(node, name),
          change: (node, on) => unawaited(
            on ? cubit.link(name, node: node) : cubit.unlink(name, node: node),
          ),
        ),
      for (final s in bench.globals)
        if (!board.workbench.off.contains(s.name))
          (
            name: s.name,
            kind: 'global',
            checked: (node) => !off(node, s.name),
            change: (node, on) =>
                unawaited(cubit.toggle(s.name, on: on, node: node)),
          ),
      // As de fora do Egeon valem para todos sem estar aqui; entram na grade
      // só quando algum agente as desligou (ou mexeu e falta reiniciar), para
      // a volta ficar à mão.
      for (final s in board.library)
        if (!s.editable &&
            agents.any((a) => off(a, s.name) || restart(a, s.name)))
          (
            name: s.name,
            kind: s.source == SkillSource.repo ? 'do repositório' : 'importada',
            checked: (node) => !off(node, s.name),
            change: (node, on) =>
                unawaited(cubit.toggle(s.name, on: on, node: node)),
          ),
    ];
    final rows = [
      for (final r in all)
        if (matches(r.name)) r,
    ];
    final head = EgeonType.caption.copyWith(color: c.textSecondary);
    const cell = EdgeInsets.symmetric(
      horizontal: EgeonSpace.s1,
      vertical: EgeonSpace.s1 + 3,
    );
    final line = BorderSide(color: c.lineSubtle);
    final anyPending = rows.any((r) => agents.any((a) => pending(a, r.name)));
    final anyRestart = rows.any((r) => agents.any((a) => restart(a, r.name)));
    final table = Table(
      key: const ValueKey('chat-skills-grid'),
      columnWidths: {
        0: const FlexColumnWidth(46),
        for (var i = 0; i < agents.length; i++)
          i + 1: FlexColumnWidth(54 / agents.length),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: line, bottom: BorderSide.none),
      children: [
        TableRow(
          decoration: BoxDecoration(border: Border(bottom: line)),
          children: [
            Padding(
              padding: cell,
              child: Text('Skill', style: head),
            ),
            for (final a in agents)
              Padding(
                padding: cell,
                child: Text(
                  a,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: head.copyWith(color: agentIdentity(a).color(c)),
                ),
              ),
          ],
        ),
        for (final row in rows)
          TableRow(
            children: [
              Padding(
                key: ValueKey('chat-grid-${row.name}'),
                padding: cell,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      row.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.monoMeta.copyWith(color: c.textPrimary),
                    ),
                    Text(
                      row.kind,
                      style: EgeonType.caption.copyWith(
                        color: c.textSecondary,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
              for (final a in agents)
                Padding(
                  padding: cell,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: EgeonSpace.s1,
                    children: [
                      Semantics(
                        label: switch ((
                          pending(a, row.name),
                          restart(a, row.name),
                        )) {
                          (_, true) =>
                            '${row.name} para $a, vale quando reiniciar',
                          (true, _) =>
                            '${row.name} para $a, vale na próxima mensagem',
                          _ => '${row.name} para $a',
                        },
                        child: Checkbox(
                          key: ValueKey('chat-grid-${row.name}-$a'),
                          checked: row.checked(a),
                          onChanged: (on) => row.change(a, on),
                        ),
                      ),
                      if (restart(a, row.name))
                        _RestartDot(
                          key: ValueKey('chat-restart-${row.name}-$a'),
                        )
                      else if (pending(a, row.name))
                        _PendingDot(
                          key: ValueKey('chat-pending-${row.name}-$a'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
      ],
    );
    if (!anyPending && !anyRestart) return table;
    Widget legend(Widget dot, String text) => Padding(
      padding: const EdgeInsets.only(top: EgeonSpace.s1),
      child: Row(
        spacing: EgeonSpace.s1 + 2,
        children: [
          dot,
          Text(
            text,
            style: EgeonType.caption.copyWith(
              color: c.textSecondary,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        table,
        if (anyPending)
          legend(const _PendingDot(), 'vale na próxima mensagem do agente'),
        if (anyRestart)
          legend(const _RestartDot(), 'vale quando reiniciar o terminal'),
      ],
    );
  }
}

/// A desligada que o agente ainda enxerga até o terminal reiniciar.
class _RestartDot extends StatelessWidget {
  const _RestartDot({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: StatusDot(Status.waiting, size: StatusDotSize.sm),
  );
}

/// A mudança que o agente ainda não recebeu: o ponto azul do design.
class _PendingDot extends StatelessWidget {
  const _PendingDot({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: StatusDot(Status.running, size: StatusDotSize.sm),
  );
}
