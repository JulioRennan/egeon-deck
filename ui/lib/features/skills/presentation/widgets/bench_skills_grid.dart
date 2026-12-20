import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/checkbox.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/skill_entry.dart';
import '../../domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import 'skill_tiles.dart';
import 'skills_bench_view.dart';

/// Uma linha da grade: a skill, de onde ela vem, e por agente se vale.
typedef _GridRow = ({
  String name,
  String kind,
  bool Function(String node) checked,
  void Function(String node, bool on) change,
});

/// O que a grade sabe de uma skill em cada agente.
class _Board {
  _Board(this.board, SkillsCubit cubit)
    : agents = [for (final n in board.nodes) n.node] {
    final bench = BenchSkills(board);
    final agents = this.agents;
    rows = <_GridRow>[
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
        // A desligada na bancada inteira não é ativa: fica só nas Globais.
        if (!s.editable &&
            !board.workbench.off.contains(s.name) &&
            agents.any((a) => off(a, s.name) || restart(a, s.name)))
          (
            name: s.name,
            kind: s.source == SkillSource.repo ? 'do repositório' : 'importada',
            checked: (node) => !off(node, s.name),
            change: (node, on) =>
                unawaited(cubit.toggle(s.name, on: on, node: node)),
          ),
    ];
  }

  final SkillsBoard board;
  final List<String> agents;
  late final List<_GridRow> rows;

  bool linked(String node, String name) =>
      board.node(node)?.links.linked.contains(name) ?? false;
  bool off(String node, String name) =>
      board.node(node)?.links.off.contains(name) ?? false;
  bool pending(String node, String name) =>
      board.node(node)?.pending.contains(name) ?? false;
  bool restart(String node, String name) =>
      board.node(node)?.restart.contains(name) ?? false;

  /// O ponto do que ainda não chegou ao agente; [keyed] só na linha, para o
  /// popover não repetir a chave.
  Widget? mark(String node, String name, {bool keyed = false}) =>
      restart(node, name)
      ? _RestartDot(key: keyed ? ValueKey('chat-restart-$name-$node') : null)
      : pending(node, name)
      ? _PendingDot(key: keyed ? ValueKey('chat-pending-$name-$node') : null)
      : null;

  String label(String node, String name) =>
      switch ((pending(node, name), restart(node, name))) {
        (_, true) => '$name para $node, vale quando reiniciar',
        (true, _) => '$name para $node, vale na próxima mensagem',
        _ => '$name para $node',
      };
}

/// Quem tem o quê: uma linha por skill (as do padrão, as por agente e as
/// globais) com os agentes em que ela vale, na cor de cada um. O clique abre
/// o popover de marcar agente por agente — cabe qualquer número deles.
/// Na aba "Nesta bancada" do painel de skills.
class BenchSkillsGrid extends StatelessWidget {
  const BenchSkillsGrid({
    required this.board,
    this.matches = _all,
    this.empty = const SizedBox.shrink(),
    this.onOpen,
    super.key,
  });

  /// "Ver a skill", no popover: o detalhe dela.
  final ValueChanged<String>? onOpen;

  /// O que mostrar quando nenhuma linha sobra.
  final Widget empty;

  final SkillsBoard board;

  /// A busca do cabeçalho: só as linhas que passam por ela.
  final bool Function(String name) matches;

  static bool _all(String _) => true;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final data = _Board(board, context.read<SkillsCubit>());
    final agents = data.agents;
    final rows = [
      for (final r in data.rows)
        if (matches(r.name)) r,
    ];
    if (rows.isEmpty) return empty;
    final anyPending = rows.any(
      (r) => agents.any((a) => data.pending(a, r.name)),
    );
    final anyRestart = rows.any(
      (r) => agents.any((a) => data.restart(a, r.name)),
    );
    final table = Column(
      key: const ValueKey('chat-skills-grid'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: skillsDivided([
        for (final row in rows)
          _SkillRow(
            key: ValueKey('chat-grid-${row.name}'),
            row: row,
            data: data,
            onOpen: onOpen,
          ),
      ]),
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

/// A linha de uma skill: o nome, de onde vem e os agentes em que vale.
class _SkillRow extends StatelessWidget {
  const _SkillRow({
    required this.row,
    required this.data,
    this.onOpen,
    super.key,
  });

  final _GridRow row;
  final _Board data;
  final ValueChanged<String>? onOpen;

  void _open(BuildContext context, Rect anchor) {
    final cubit = context.read<SkillsCubit>();
    showPopover(
      context,
      anchor: anchor,
      width: 300,
      padding: const EdgeInsets.all(EgeonSpace.s2),
      // O popover mora no Overlay, fora da árvore do painel: leva o cubit e
      // se refaz a cada quadro novo, para a caixa marcada aparecer na hora.
      builder: (_, close) => BlocProvider.value(
        value: cubit,
        child: BlocBuilder<SkillsCubit, SkillsState>(
          builder: (context, state) => switch (state) {
            SkillsWaiting() => const SizedBox.shrink(),
            SkillsShown(:final board) => _AgentsPicker(
              name: row.name,
              data: _Board(board, cubit),
              onClose: close,
              onOpen: onOpen == null
                  ? null
                  : () {
                      close();
                      onOpen!(row.name);
                    },
            ),
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final name = row.name;
    final shown = [
      for (final a in data.agents)
        if (row.checked(a) || data.mark(a, name) != null) a,
    ];
    return Pressable(
      onPressed: () {
        final box = context.findRenderObject()! as RenderBox;
        _open(context, box.localToGlobal(Offset.zero) & box.size);
      },
      semanticLabel: '$name: escolher os agentes',
      builder: (context, s) => DecoratedBox(
        decoration: BoxDecoration(
          color: s.hovered || s.pressed
              ? EgeonColors.overlay4
              : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: EgeonSpace.s2,
            vertical: EgeonSpace.s2,
          ),
          child: Row(
            spacing: EgeonSpace.s2,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: EgeonSpace.s1 + 2,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: EgeonSpace.s2,
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EgeonType.monoMeta.copyWith(
                              color: c.textPrimary,
                            ),
                          ),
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
                    if (shown.isEmpty)
                      Text(
                        'nenhum agente',
                        style: EgeonType.caption.copyWith(
                          color: c.textMuted,
                          fontWeight: FontWeight.w400,
                        ),
                      )
                    else
                      Wrap(
                        spacing: EgeonSpace.s1,
                        runSpacing: EgeonSpace.s1,
                        children: [
                          for (final a in shown)
                            NodeTag(
                              a,
                              off: !row.checked(a),
                              mark: data.mark(a, name, keyed: true),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
              Text(
                '${data.agents.where(row.checked).length}/${data.agents.length}',
                style: EgeonType.monoMeta.copyWith(color: c.textMuted),
              ),
              EgIcon(EgIcons.chevronDown, size: 12, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// O popover de uma skill: uma caixa por agente.
class _AgentsPicker extends StatelessWidget {
  const _AgentsPicker({
    required this.name,
    required this.data,
    required this.onClose,
    this.onOpen,
  });

  final String name;
  final _Board data;
  final VoidCallback? onOpen;
  final VoidCallback onClose;

  /// Tirar a skill da bancada. A que foi vinculada aqui (padrão ou por
  /// agente) sai da bancada e de cada agente; a que vem de fora (global,
  /// importada, do repositório) não se desvincula, só se desliga na bancada.
  Widget _remove(BuildContext context, _GridRow row) {
    final cubit = context.read<SkillsCubit>();
    final linked = row.kind == 'padrão' || row.kind == 'por agente';
    return Button(
      key: ValueKey('chat-grid-remove-$name'),
      label: linked ? 'Tirar da bancada' : 'Desligar na bancada',
      icon: linked ? EgIcons.trash : EgIcons.x,
      kind: ButtonKind.danger,
      size: ButtonSize.sm,
      onPressed: () {
        onClose();
        unawaited(
          linked ? cubit.unlinkEverywhere(name) : cubit.toggle(name, on: false),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final row = data.rows.where((r) => r.name == name).firstOrNull;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s1,
            EgeonSpace.s1,
            EgeonSpace.s1,
            EgeonSpace.s2,
          ),
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.monoMeta.copyWith(color: c.textPrimary),
          ),
        ),
        if (row == null)
          Text(
            'Saiu da bancada.',
            style: EgeonType.caption.copyWith(color: c.textMuted),
          )
        else
          for (final a in data.agents)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s1,
                vertical: EgeonSpace.s1,
              ),
              child: Row(
                spacing: EgeonSpace.s2,
                children: [
                  Semantics(
                    label: data.label(a, name),
                    child: Checkbox(
                      key: ValueKey('chat-grid-$name-$a'),
                      checked: row.checked(a),
                      onChanged: (on) => row.change(a, on),
                      label: Text(
                        a,
                        style: EgeonType.small.copyWith(
                          color: agentIdentity(a).color(c),
                        ),
                      ),
                    ),
                  ),
                  ?data.mark(a, name),
                ],
              ),
            ),
        if (row != null)
          Padding(
            padding: const EdgeInsets.only(top: EgeonSpace.s2),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: EgeonSpace.s1,
              runSpacing: EgeonSpace.s1,
              children: [
                _remove(context, row),
                if (onOpen != null)
                  Button(
                    key: ValueKey('chat-grid-open-$name'),
                    label: 'Ver a skill',
                    iconRight: EgIcons.chevronRight,
                    kind: ButtonKind.ghost,
                    size: ButtonSize.sm,
                    onPressed: onOpen,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
