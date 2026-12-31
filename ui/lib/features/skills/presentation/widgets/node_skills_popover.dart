import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'skill_drag.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_tiles.dart';

/// As skills de um terminal: as dele, as herdadas com a origem (as globais
/// com o desligar aqui), e trazer mais da biblioteca.
class NodeSkillsPopover extends StatelessWidget {
  const NodeSkillsPopover({
    required this.nodeId,
    required this.benchName,
    required this.onClose,
    super.key,
  });

  final String nodeId;
  final String benchName;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => BlocBuilder<SkillsCubit, SkillsState>(
    builder: (context, state) {
      final board = state.board;
      final node = board?.node(nodeId);
      if (board == null || node == null) {
        return const Padding(
          padding: EdgeInsets.all(EgeonSpace.s3),
          child: Text('Este terminal não recebe skills.'),
        );
      }
      return _body(context, board, node);
    },
  );

  Widget _body(BuildContext context, SkillsBoard board, NodeSkills node) {
    final c = context.eg;
    final panel = context.read<SkillsPanelCubit>();
    final own = node.effective.where((e) => e.from == SkillOrigin.node);
    // As de fora ligadas ou desligadas depois da subida: a chave já diz o
    // estado novo, e a linha avisa que só pega ao reiniciar.
    bool restarting(String name) => node.restart.contains(name);
    final inherited = node.effective.where((e) => e.from != SkillOrigin.node);
    // O que foi desligado só aqui sai do que vale; volta pela chave.
    final offHere = {
      for (final s in board.library)
        if (node.links.off.contains(s.name) &&
            !node.effective.any((e) => e.name == s.name))
          s.name: s,
    }.values.toList();
    final offNames = {for (final s in offHere) s.name};
    // Da bancada, globais e as de fora, cada uma sempre no seu lugar: desligar
    // não tira a linha de onde ela estava.
    int rank(String name) {
      if (board.workbench.linked.contains(name)) return 0;
      final skill = board.skill(name);
      return skill != null && skill.editable ? 1 : 2;
    }

    final order = {for (final (i, s) in board.library.indexed) s.name: i};
    final received = [...inherited.map((e) => e.name), ...offNames]
      ..sort((a, b) {
        final by = rank(a).compareTo(rank(b));
        return by != 0 ? by : (order[a] ?? 0).compareTo(order[b] ?? 0);
      });
    void open(String name) {
      onClose();
      panel.showDetail(name);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s2,
            0,
            EgeonSpace.s2,
            10,
          ),
          child: SizedBox(
            height: 24,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Skills do $nodeId',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.label.copyWith(
                      color: c.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                SkillLink(
                  key: const ValueKey('node-open-library'),
                  label: 'Abrir biblioteca',
                  onPressed: () {
                    onClose();
                    panel.showLibrary();
                  },
                ),
              ],
            ),
          ),
        ),
        if (node.delivery != SkillDelivery.live)
          Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
            child: NoticeBanner(
              tone: node.delivery == SkillDelivery.none
                  ? BannerTone.attention
                  : BannerTone.info,
              child: Text(
                node.delivery == SkillDelivery.none
                    ? 'Este terminal roda um comando próprio: não recebe '
                          'skills.'
                    : 'Este CLI recebe as skills num índice nas instruções: '
                          'mudanças valem ao reiniciar o terminal.',
              ),
            ),
          ),
        if (node.conflicts.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
            child: NoticeBanner(
              tone: BannerTone.attention,
              child: Text(
                'Com o mesmo nome de uma skill do CLI ou do projeto: '
                '${node.conflicts.join(', ')}.',
              ),
            ),
          ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              const SkillGroupLabel(
                'Só deste terminal',
                padding: EdgeInsets.fromLTRB(8, 4, 8, 2),
              ),
              const SizedBox(height: EgeonSpace.s2),
              LayoutBuilder(
                builder: (context, box) {
                  final width =
                      (box.maxWidth - 2 * _side - 3 * EgeonSpace.s1) / 4 - 0.01;
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: _side),
                    child: Wrap(
                      spacing: EgeonSpace.s1,
                      runSpacing: EgeonSpace.s1,
                      children: [
                        for (final e in own)
                          SizedBox(
                            width: width,
                            child: _own(context, board, e.name, open),
                          ),
                        SizedBox(
                          width: width,
                          child: _add(context, board, node),
                        ),
                      ],
                    ),
                  );
                },
              ),
              if (inherited.isNotEmpty || offHere.isNotEmpty) ...[
                const SizedBox(height: 12),
                const SkillGroupLabel(
                  'Herdadas',
                  padding: EdgeInsets.fromLTRB(8, 4, 8, 2),
                ),
              ],
              for (final name in received)
                _inherited(
                  context,
                  board,
                  name,
                  key: offNames.contains(name)
                      ? 'node-off-$name'
                      : 'node-inherited-$name',
                  on: !offNames.contains(name),
                  restart: restarting(name),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _own(
    BuildContext context,
    SkillsBoard board,
    String name,
    ValueChanged<String> open,
  ) => _Slot(
    key: ValueKey('node-own-$name'),
    label: name,
    tooltip: board.skill(name)?.description ?? name,
    onPressed: (_) => open(name),
    builder: (_) => SkillItem(skillFigure(board, name), size: _ownSize),
  );

  static const _ownSize = 52.0;
  static const _side = 4.0;

  Widget _add(BuildContext context, SkillsBoard board, NodeSkills node) {
    final free = [
      for (final s in board.library)
        if (s.editable &&
            !node.effective.any((e) => e.name == s.name) &&
            !(s.global && node.links.off.contains(s.name)))
          s,
    ];
    return _Slot(
      key: const ValueKey('node-add-skill'),
      label: 'Adicionar',
      muted: true,
      tooltip: 'Adicionar a este terminal',
      onPressed: (anchor) => showMenu(
        context,
        anchor: anchor,
        width: 280,
        items: [
          if (free.isEmpty) const MenuItem('Tudo da biblioteca já vale aqui'),
          for (final s in free)
            MenuItem(
              s.name,
              tooltip: s.description,
              leading: SkillItemImage(
                skillFigure(board, s.name).item,
                size: 24,
              ),
              onSelected: () => unawaited(
                linkSkill(
                  context,
                  s.name,
                  node: nodeId,
                  to: '$benchName/$nodeId',
                ),
              ),
            ),
        ],
      ),
      builder: (hovered) => SkillAddSlot(size: _ownSize, hovered: hovered),
    );
  }

  Widget _inherited(
    BuildContext context,
    SkillsBoard board,
    String name, {
    required String key,
    required bool on,
    required bool restart,
  }) {
    final c = context.eg;
    final skill = board.skill(name);
    final global = skill != null && skill.editable && skill.global;
    final origin = switch (skill?.source) {
      final SkillSource source? when source != SkillSource.egeon =>
        source.label,
      _ => board.workbench.linked.contains(name) ? 'Da bancada' : 'Global',
    };
    return Padding(
      key: ValueKey(key),
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
      child: Row(
        spacing: EgeonSpace.s3,
        children: [
          SkillItem(
            skillFigure(board, name),
            size: 36,
            off: !on,
            global: global,
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.small.copyWith(
                    fontWeight: FontWeight.w600,
                    color: on ? c.textPrimary : c.textSecondary,
                  ),
                ),
                Text(
                  restart
                      ? '$origin · vale quando reiniciar'
                      : on
                      ? origin
                      : 'Desligada neste terminal',
                  key: restart ? ValueKey('node-restart-$name') : null,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: libraryText(context),
                ),
              ],
            ),
          ),
          Toggle(
            key: ValueKey('node-toggle-$name'),
            on: on,
            onChanged: (on) => unawaited(
              context.read<SkillsCubit>().toggle(name, on: on, node: nodeId),
            ),
          ),
        ],
      ),
    );
  }
}

/// Um item do terminal, ou o lugar de mais um: o desenho e o nome embaixo.
class _Slot extends StatelessWidget {
  const _Slot({
    required this.label,
    required this.tooltip,
    required this.onPressed,
    required this.builder,
    this.muted = false,
    super.key,
  });

  final String label;
  final String tooltip;
  final bool muted;

  /// Recebe onde o item está na tela, para ancorar um menu.
  final ValueChanged<Rect> onPressed;
  final Widget Function(bool hovered) builder;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: tooltip,
      child: Pressable(
        onPressed: () {
          final box = context.findRenderObject();
          if (box is RenderBox) {
            onPressed(box.localToGlobal(Offset.zero) & box.size);
          }
        },
        semanticLabel: label,
        builder: (context, state) => Container(
          padding: const EdgeInsets.symmetric(
            vertical: EgeonSpace.s2,
            horizontal: EgeonSpace.s05,
          ),
          decoration: BoxDecoration(
            color: state.hovered && !muted ? c.steel : null,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Column(
            spacing: 6,
            children: [
              builder(state.hovered),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: libraryMeta(context).copyWith(
                  height: 14 / 11,
                  color: muted ? c.textSecondary : EgeonColors.soft,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
