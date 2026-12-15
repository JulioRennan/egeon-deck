import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_entry.dart';
import '../../domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'skill_detail_view.dart';
import 'skill_drag.dart';
import 'skill_editor_dialog.dart';
import 'skill_tiles.dart';
import 'skills_bench_view.dart';

/// O botão Skills no topo da Geral, ao lado da Fila: quantas a bancada tem, e
/// no clique o painel à direita.
class BenchSkillsChatButton extends StatelessWidget {
  const BenchSkillsChatButton({
    required this.open,
    required this.onToggle,
    super.key,
  });

  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) => BlocBuilder<SkillsCubit, SkillsState>(
    builder: (context, state) => Button(
      key: const ValueKey('chat-skills-bench'),
      label: switch (state.board) {
        final board? => 'Skills ${BenchSkills(board).count}',
        null => 'Skills',
      },
      icon: EgIcons.skill,
      size: ButtonSize.sm,
      kind: ButtonKind.ghost,
      selected: open,
      onPressed: onToggle,
    ),
  );
}

/// As skills da bancada no chat, à direita da Geral como a Fila: o padrão da
/// bancada (o que agente novo já recebe) e a grade de quem tem o quê, de
/// marcar para ligar.
class BenchSkillsChatPanel extends StatelessWidget {
  const BenchSkillsChatPanel({
    required this.benchName,
    required this.onClose,
    required this.onShowCanvas,
    this.benchColor,
    this.detail,
    this.onDetail,
    this.agentStatus,
    super.key,
  });

  static const width = 360.0;

  final String benchName;
  final Color? benchColor;
  final VoidCallback onClose;

  /// A skill aberta no painel (o ⇥ do menu /); nula, a bancada.
  final String? detail;

  /// Voltar do detalhe: quem guarda a skill aberta é a conversa.
  final ValueChanged<String?>? onDetail;
  final Widget Function(String node)? agentStatus;

  /// Troca para o canvas: a biblioteca abre lá, no painel.
  final VoidCallback onShowCanvas;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return DecoratedBox(
      key: const ValueKey('chat-skills-panel'),
      decoration: BoxDecoration(
        color: c.graphite,
        border: Border(left: BorderSide(color: c.lineSubtle)),
      ),
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              height: EgeonSize.titlebar + EgeonSpace.s3,
              padding: const EdgeInsets.only(
                left: EgeonSpace.s4,
                right: EgeonSpace.s3,
              ),
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: c.lineSubtle)),
              ),
              child: Row(
                spacing: EgeonSpace.s2,
                children: [
                  Text(
                    'Skills da bancada',
                    style: EgeonType.label.copyWith(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Flexible(
                    child: Text(
                      benchName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.label.copyWith(
                        color: benchColor ?? c.accent,
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    key: const ValueKey('chat-skills-close'),
                    icon: EgIcons.x,
                    tooltip: 'Fechar',
                    compact: true,
                    onPressed: onClose,
                  ),
                ],
              ),
            ),
            Expanded(
              child: BlocBuilder<SkillsCubit, SkillsState>(
                builder: (context, state) => switch (state) {
                  SkillsWaiting() => const Center(child: Spinner()),
                  SkillsShown(:final board) => switch (detail) {
                    final name? => SkillDetailView(
                      key: const ValueKey('chat-skill-detail'),
                      board: board,
                      name: name,
                      benchName: benchName,
                      benchColor: benchColor,
                      agentStatus: agentStatus,
                      backLabel: 'Skills da bancada',
                      onBack: () => onDetail?.call(null),
                      onEdit: (name) => unawaited(
                        showSkillEditor(
                          context,
                          name: name,
                          benchName: benchName,
                        ),
                      ),
                    ),
                    null => _Body(board: board, benchName: benchName),
                  },
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s4,
                vertical: EgeonSpace.s3,
              ),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: c.lineSubtle)),
              ),
              alignment: Alignment.centerRight,
              child: SkillLink(
                key: const ValueKey('chat-skills-library'),
                label: 'Abrir biblioteca',
                onPressed: () {
                  context.read<SkillsPanelCubit>().showLibrary();
                  onShowCanvas();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.board, required this.benchName});

  final SkillsBoard board;
  final String benchName;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<SkillsCubit>();
    final bench = BenchSkills(board);
    final hint = EgeonType.caption.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w400,
    );
    return ListView(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s4,
        vertical: EgeonSpace.s3 + 2,
      ),
      children: [
        _Heading('Padrão da bancada', hint: 'agentes novos já nascem com elas'),
        const SizedBox(height: EgeonSpace.s1),
        for (final name in bench.shared)
          SkillTile(
            key: ValueKey('chat-default-$name'),
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s2,
              vertical: EgeonSpace.s1 + 3,
            ),
            title: SkillName(name),
            trailing: IconButton(
              key: ValueKey('chat-default-remove-$name'),
              icon: EgIcons.x,
              tooltip: 'Tirar do padrão',
              compact: true,
              onPressed: () => unawaited(cubit.unlink(name)),
            ),
          ),
        const SizedBox(height: EgeonSpace.s1),
        SkillAddField(
          key: const ValueKey('chat-default-add'),
          label: 'Adicionar ao padrão…',
          emptyLabel: 'Tudo da biblioteca já está no padrão',
          skills: bench.addable,
          onPick: (s) =>
              unawaited(linkSkill(context, s.name, to: 'bancada $benchName')),
        ),
        const SizedBox(height: EgeonSpace.s5),
        _Heading('Quem tem o quê', hint: 'marque para ligar'),
        const SizedBox(height: EgeonSpace.s1 + 2),
        if (board.nodes.isEmpty)
          Text('Nenhum agente nesta bancada.', style: hint)
        else
          _Grid(board: board, bench: bench),
        const SizedBox(height: EgeonSpace.s5),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: EgeonSpace.s2,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: EgeonSpace.s05),
              child: EgIcon(
                EgIcons.lock,
                size: EgeonSize.iconSm - 2,
                color: c.textSecondary,
              ),
            ),
            Expanded(
              child: Text(
                'Skills do repositório e da máquina variam por ferramenta. '
                'Veja em Skills de cada agente.',
                style: hint,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {required this.hint});

  final String text;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            text,
            style: EgeonType.small.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Text(
          hint,
          style: EgeonType.caption.copyWith(
            color: c.textSecondary,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

/// Uma linha da grade: a skill, de onde ela vem, e por agente se vale.
typedef _GridRow = ({
  String name,
  String kind,
  bool Function(String node) checked,
  void Function(String node, bool on) change,
});

/// A grade agentes × skills: as do padrão, as por agente e as globais.
class _Grid extends StatelessWidget {
  const _Grid({required this.board, required this.bench});

  final SkillsBoard board;
  final BenchSkills bench;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<SkillsCubit>();
    final agents = [for (final n in board.nodes) n.node];
    bool linked(String node, String name) =>
        board.node(node)?.links.linked.contains(name) ?? false;
    bool off(String node, String name) =>
        board.node(node)?.links.off.contains(name) ?? false;
    bool pending(String node, String name) =>
        board.node(node)?.pending.contains(name) ?? false;
    bool restart(String node, String name) =>
        board.node(node)?.restart.contains(name) ?? false;
    final rows = <_GridRow>[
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
