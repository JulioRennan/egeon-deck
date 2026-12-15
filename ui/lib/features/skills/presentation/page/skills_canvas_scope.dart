import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/shell_layers.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/skill_drag_cubit.dart';
import '../widgets/skill_drag.dart';
import '../widgets/skills_panel.dart';
import 'skills_scope.dart';

/// O canvas da bancada com as skills: o quadro dela para os chips e cards, e o
/// canvas inteiro como lugar de soltar uma skill (a bancada toda), com a faixa
/// que diz isso enquanto uma skill está no ar.
class SkillsCanvasScope extends StatelessWidget {
  const SkillsCanvasScope({
    required this.workbenchId,
    required this.benchName,
    required this.child,
    this.benchColor,
    super.key,
  });

  final String workbenchId;
  final String benchName;
  final Color? benchColor;
  final Widget child;

  @override
  Widget build(BuildContext context) => SkillsScope(
    workbenchId: workbenchId,
    child: SkillDropTarget(
      label: 'bancada $benchName',
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          child,
          BlocBuilder<SkillDragCubit, SkillDragState>(
            builder: (context, drag) => switch (drag) {
              SkillDragIdle() => const SizedBox.shrink(),
              SkillDragging() => Positioned(
                left: EgeonSpace.s6,
                right:
                    ShellLayers.canvasMargin +
                    SkillsPanel.width +
                    EgeonSpace.s6,
                bottom: EgeonSpace.s6,
                height: _zoneHeight,
                child: _CanvasZone(
                  benchName: benchName,
                  benchColor: benchColor,
                ),
              ),
            },
          ),
        ],
      ),
    ),
  );

  static const _zoneHeight = 72.0;
}

class _CanvasZone extends StatelessWidget {
  const _CanvasZone({required this.benchName, this.benchColor});

  final String benchName;
  final Color? benchColor;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return IgnorePointer(
      child: Stack(
        key: const ValueKey('skill-canvas-zone'),
        fit: StackFit.expand,
        children: [
          DashedRing(
            color: c.accent.withValues(alpha: 0.5),
            radius: EgeonRadius.lg,
          ),
          Center(
            child: Text.rich(
              TextSpan(
                style: EgeonType.small.copyWith(
                  color: c.accent,
                  decoration: TextDecoration.none,
                ),
                children: [
                  const TextSpan(text: 'Soltar no canvas: a bancada '),
                  TextSpan(
                    text: benchName,
                    style: TextStyle(
                      color: benchColor ?? c.accent,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const TextSpan(text: ' inteira'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
