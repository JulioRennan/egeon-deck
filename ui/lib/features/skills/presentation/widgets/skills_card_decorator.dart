import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/dashed_ring.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/skill_drag_cubit.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import 'skill_drag.dart';

/// Um card do canvas como lugar de soltar uma skill (só aquele terminal). Com
/// uma skill no ar, o card de agente mostra que aceita (tracejado; debaixo do
/// ponteiro, aceso com "Soltar: só neste terminal") e o shell apaga, que ele
/// não usa skills. Com uma skill aberta no painel, o card em que ela vale fica
/// em foco.
class SkillsCardDecorator extends StatelessWidget {
  const SkillsCardDecorator({
    required this.nodeId,
    required this.address,
    required this.child,
    super.key,
  });

  final String nodeId;

  /// `bancada/nó`, como a etiqueta do arrasto mostra.
  final String address;
  final Widget child;

  static const _radius = EgeonRadius.lg;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final skills = context.watch<SkillsCubit>();
    final board = skills.state.board;
    final node = board?.node(nodeId);
    final dragging = switch (context.watch<SkillDragCubit>().state) {
      final SkillDragging d => d.from(skills.workbenchId),
      SkillDragIdle() => false,
    };
    final panel = context.watch<SkillsPanelCubit>().state;
    return SkillDropTarget(
      label: address,
      node: nodeId,
      child: child,
      builder: (context, over, child) {
        if (dragging) {
          // O quadro só lista os agentes: fora dele é shell.
          if (board != null && node == null) return _Shell(child: child);
          return _Accepting(over: over, child: child);
        }
        final focused =
            panel is SkillsPanelDetail &&
            (node?.effective.any((e) => e.name == panel.name) ?? false);
        if (!focused) return child;
        return _Ringed(
          ring: DecoratedBox(
            key: ValueKey('skill-highlight-$nodeId'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(_radius),
              border: Border.all(color: c.accent.withValues(alpha: 0.4)),
            ),
          ),
          child: child,
        );
      },
    );
  }
}

class _Ringed extends StatelessWidget {
  const _Ringed({required this.ring, required this.child});

  final Widget ring;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned.fill(child: IgnorePointer(child: ring)),
    ],
  );
}

/// O card de agente com uma skill no ar.
class _Accepting extends StatelessWidget {
  const _Accepting({required this.over, required this.child});

  final bool over;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (!over) {
      return _Ringed(
        ring: DashedRing(
          color: c.accent.withValues(alpha: 0.5),
          radius: SkillsCardDecorator._radius,
        ),
        child: child,
      );
    }
    return _Ringed(
      ring: DecoratedBox(
        key: const ValueKey('skill-drop-over'),
        decoration: BoxDecoration(
          color: c.accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(SkillsCardDecorator._radius),
          border: Border.all(color: c.accent, width: EgeonBorder.focus),
        ),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s5),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: c.primary,
                borderRadius: BorderRadius.circular(EgeonRadius.md),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: EgeonSpace.s3,
                  vertical: EgeonSpace.s1 + 2,
                ),
                child: Text(
                  'Soltar: só neste terminal',
                  style: EgeonType.small.copyWith(
                    color: c.onPrimary,
                    fontWeight: FontWeight.w500,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
      child: child,
    );
  }
}

/// O shell com uma skill no ar: apagado, e embaixo o porquê.
class _Shell extends StatelessWidget {
  const _Shell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    clipBehavior: Clip.none,
    children: [
      Opacity(opacity: EgeonOpacity.disabled, child: child),
      Positioned(
        left: 0,
        right: 0,
        bottom: -(EgeonSpace.s4 + EgeonSpace.s4),
        child: IgnorePointer(
          child: Text(
            'shell não usa skills',
            textAlign: TextAlign.center,
            style: EgeonType.caption.copyWith(
              color: context.eg.textMuted,
              fontWeight: FontWeight.w400,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    ],
  );
}
