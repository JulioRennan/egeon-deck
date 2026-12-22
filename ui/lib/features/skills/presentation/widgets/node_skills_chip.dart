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
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'node_skills_popover.dart';

/// A pastilha de skills na barra do card de agente: quantas valem ali. O
/// clique abre o que vale no terminal, de onde veio, e o que dá para mudar.
class NodeSkillsChip extends StatefulWidget {
  const NodeSkillsChip({
    required this.nodeId,
    required this.benchName,
    this.benchColor,
    super.key,
  });

  final String nodeId;
  final String benchName;
  final Color? benchColor;

  @override
  State<NodeSkillsChip> createState() => _NodeSkillsChipState();
}

class _NodeSkillsChipState extends State<NodeSkillsChip> {
  /// A altura da pastilha no cabeçalho do card.
  static const chipHeight = EgeonSpace.s5 + EgeonSpace.s05;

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
      anchor: box.localToGlobal(Offset.zero) & box.size,
      placement: PopoverPlacement.bottomEnd,
      width: 360,
      padding: const EdgeInsets.all(EgeonSpace.s2),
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
          benchColor: widget.benchColor,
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
        final node = state.board?.node(widget.nodeId);
        if (node == null) return const SizedBox.shrink();
        // Aberto, ou com a skill do painel valendo aqui: o card em foco.
        final lit =
            _open != null ||
            (detail != null && node.effective.any((e) => e.name == detail));
        return Tooltip(
          message: 'Skills deste terminal',
          child: Pressable(
            key: ValueKey('node-skills-${widget.nodeId}'),
            onPressed: _show,
            builder: (context, press) {
              final color = lit
                  ? c.accent
                  : press.hovered
                  ? c.textPrimary
                  : c.textSecondary;
              return DecoratedBox(
                key: ValueKey('node-skills-chip-${widget.nodeId}'),
                decoration: BoxDecoration(
                  color: lit
                      ? c.accentSoft
                      : press.hovered
                      ? c.steel
                      : null,
                  borderRadius: BorderRadius.circular(EgeonRadius.sm),
                ),
                child: SizedBox(
                  height: chipHeight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: EgeonSpace.s2,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        EgIcon(
                          EgIcons.sparkle,
                          size: EgeonSize.iconSm - 2,
                          color: color,
                        ),
                        const SizedBox(width: EgeonSpace.s1),
                        Text(
                          node.effective.length == 1
                              ? '1 skill'
                              : '${node.effective.length} skills',
                          style: EgeonType.caption.copyWith(
                            color: color,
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
