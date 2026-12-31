import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'node_skills_popover.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';

/// A pastilha de skills na barra do card de agente: os itens das primeiras,
/// começando pelas só dele, e quantas valem ali. O clique abre o que vale no terminal, de onde veio, e o que dá para mudar.
class NodeSkillsChip extends StatefulWidget {
  const NodeSkillsChip({
    required this.nodeId,
    required this.benchName,
    super.key,
  });

  final String nodeId;
  final String benchName;

  @override
  State<NodeSkillsChip> createState() => _NodeSkillsChipState();
}

class _NodeSkillsChipState extends State<NodeSkillsChip> {
  /// A altura da pastilha no cabeçalho do card.
  static const chipHeight = 24.0;

  static const _shown = 3;

  Layer? _open;

  @override
  void dispose() {
    // Fechar chama o onClosed, que não pode mais redesenhar este chip.
    final open = _open;
    _open = null;
    open?.close();
    super.dispose();
  }

  void _show() {
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final skills = context.read<SkillsCubit>();
    final panel = context.read<SkillsPanelCubit>();
    final layer = showPopover(
      context,
      // Começa antes da pastilha, para ficar dentro do card.
      anchor: (box.localToGlobal(Offset.zero) & box.size).translate(-74, 0),
      gap: 15,
      width: 348,
      radius: EgeonRadius.xl,
      surface: PopoverSurface(
        color: context.eg.carbon,
        border: EgeonColors.overlay10,
        shadow: EgeonShadow.panel,
      ),
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s2,
        EgeonSpace.s3 + 2,
        EgeonSpace.s2,
        EgeonSpace.s2,
      ),
      onClosed: () {
        if (_open != null && mounted) setState(() => _open = null);
      },
      builder: (context, close) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: skills),
          BlocProvider.value(value: panel),
        ],
        child: NodeSkillsPopover(
          nodeId: widget.nodeId,
          benchName: widget.benchName,
          onClose: close,
        ),
      ),
    );
    setState(() => _open = layer);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final detail = context.select<SkillsPanelCubit, String?>(
      (panel) => switch (panel.state) {
        SkillsPanelDetail(:final name) => name,
        _ => null,
      },
    );
    return BlocBuilder<SkillsCubit, SkillsState>(
      builder: (context, state) {
        final board = state.board;
        final node = board?.node(widget.nodeId);
        if (board == null || node == null) return const SizedBox.shrink();
        final active = {
          for (final e in node.effective)
            if (e.from == SkillOrigin.node) e.name,
          for (final e in node.effective) e.name,
        };
        // Aberto, ou com a skill do painel valendo aqui: o card em foco.
        final lit =
            _open != null ||
            (detail != null && node.effective.any((e) => e.name == detail));
        return Tooltip(
          message: active.length == 1
              ? '1 skill neste terminal'
              : '${active.length} skills neste terminal',
          child: Pressable(
            key: ValueKey('node-skills-${widget.nodeId}'),
            onPressed: _show,
            builder: (context, press) {
              final color = lit || press.hovered
                  ? c.textPrimary
                  : c.textSecondary;
              return DecoratedBox(
                key: ValueKey('node-skills-chip-${widget.nodeId}'),
                decoration: BoxDecoration(
                  color: lit || press.hovered ? c.steel : null,
                  borderRadius: BorderRadius.circular(7),
                ),
                child: SizedBox(
                  height: chipHeight,
                  child: Padding(
                    padding: EdgeInsets.only(
                      left: active.isEmpty ? EgeonSpace.s2 : EgeonSpace.s1,
                      right: EgeonSpace.s2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (active.isEmpty)
                          EgIcon(
                            EgIcons.sparkle,
                            size: EgeonSize.iconSm - 2,
                            color: color,
                          )
                        else
                          for (final (i, name) in active.take(_shown).indexed)
                            Padding(
                              padding: EdgeInsets.only(left: i == 0 ? 0 : 1),
                              child: SkillItemImage(
                                skillFigure(board, name).item,
                                size: 20,
                              ),
                            ),
                        const SizedBox(width: 6),
                        Text(
                          active.isEmpty ? 'Skills' : '${active.length}',
                          style: EgeonType.caption.copyWith(
                            color: color,
                            letterSpacing: 0,
                            fontWeight: FontWeight.w500,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}
