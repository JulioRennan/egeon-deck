import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/skill_drag_cubit.dart';
import '../cubit/skills_cubit.dart';

/// Uma skill sendo arrastada da biblioteca. O alvo debaixo do ponteiro diz em
/// [target] para onde ela vai, e a etiqueta que segue o ponteiro mostra.
class SkillDrag {
  SkillDrag(this.name, {required this.workbenchId});

  final String name;

  /// A bancada do painel de onde ela saiu: só os alvos dela aceitam.
  final String workbenchId;
  final ValueNotifier<String?> target = ValueNotifier(null);
}

/// A linha da biblioteca que se arrasta: a etiqueta em vidro segue o ponteiro,
/// e no lugar da linha fica o tracejado dela. O [SkillDragCubit] avisa a casca
/// que há uma skill no ar.
class SkillDraggable extends StatelessWidget {
  const SkillDraggable({required this.name, required this.child, super.key});

  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bench = context.read<SkillsCubit>().workbenchId;
    final drag = SkillDrag(name, workbenchId: bench);
    final cubit = context.read<SkillDragCubit>();
    return Draggable<SkillDrag>(
      data: drag,
      onDragStarted: () => cubit.start(name, workbenchId: bench),
      onDragEnd: (_) => cubit.end(),
      feedback: SkillDragLabel(drag),
      childWhenDragging: Stack(
        children: [
          Opacity(opacity: 0, child: child),
          Positioned.fill(
            child: DashedRing(
              key: ValueKey('skill-drag-slot-$name'),
              color: context.eg.lineStrong,
              radius: EgeonRadius.sm,
            ),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// A etiqueta que segue o ponteiro: o nome e, sobre um alvo, o destino.
class SkillDragLabel extends StatelessWidget {
  const SkillDragLabel(this.drag, {super.key});

  final SkillDrag drag;

  static const _radius = EgeonRadius.lg - 2;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    const none = TextDecoration.none;
    return Transform.rotate(
      angle: -0.035,
      child: Stack(
        children: [
          GlassSurface(
            radius: _radius,
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s3,
              vertical: EgeonSpace.s2,
            ),
            child: ValueListenableBuilder<String?>(
              valueListenable: drag.target,
              builder: (context, target, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    drag.name,
                    style: EgeonType.code.copyWith(
                      color: c.textPrimary,
                      decoration: none,
                    ),
                  ),
                  if (target != null)
                    Text.rich(
                      TextSpan(
                        style: EgeonType.caption.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w400,
                          decoration: none,
                        ),
                        children: [
                          const TextSpan(text: '→ '),
                          TextSpan(
                            text: target,
                            style: EgeonType.monoMeta.copyWith(
                              color: c.textPrimary,
                              decoration: none,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(_radius),
                  border: Border.all(color: c.accent.withValues(alpha: 0.4)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Onde soltar uma skill: num card, só aquele terminal ([node]); no canvas
/// ([node] nulo), a bancada inteira. Quem decide se o nó aceita é o core: o
/// shell recusa, e o aviso diz o que ele respondeu. [builder] desenha o alvo
/// com a skill em cima ou não.
class SkillDropTarget extends StatelessWidget {
  const SkillDropTarget({
    required this.label,
    required this.child,
    this.node,
    this.builder,
    super.key,
  });

  /// O destino como a etiqueta o mostra (`deck/claude`, `bancada deck`).
  final String label;
  final String? node;
  final Widget child;
  final Widget Function(BuildContext context, bool over, Widget child)? builder;

  @override
  Widget build(BuildContext context) {
    return DragTarget<SkillDrag>(
      onWillAcceptWithDetails: (details) {
        // A outra divisão da janela dividida não recebe a skill desta.
        if (details.data.workbenchId !=
            context.read<SkillsCubit>().workbenchId) {
          return false;
        }
        details.data.target.value = label;
        return true;
      },
      onLeave: (drag) {
        if (drag?.target.value == label) drag?.target.value = null;
      },
      onAcceptWithDetails: (details) {
        details.data.target.value = null;
        unawaited(linkSkill(context, details.data.name, node: node, to: label));
      },
      builder: (context, candidates, _) =>
          builder?.call(context, candidates.isNotEmpty, child) ?? child,
    );
  }
}

/// O contorno tracejado de onde a skill pode ir (e do lugar dela na lista).
class DashedRing extends StatelessWidget {
  const DashedRing({required this.color, required this.radius, super.key});

  final Color color;
  final double radius;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: CustomPaint(painter: _DashedRingPainter(color, radius)),
  );
}

class _DashedRingPainter extends CustomPainter {
  _DashedRingPainter(this.color, this.radius);

  final Color color;
  final double radius;

  static const _dash = 4.0;
  static const _gap = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    const half = EgeonBorder.hairline / 2;
    final ring = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            half,
            half,
            size.width - half * 2,
            size.height - half * 2,
          ),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = EgeonBorder.hairline;
    for (final metric in ring.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += _dash + _gap) {
        canvas.drawPath(metric.extractPath(d, d + _dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRingPainter old) =>
      old.color != color || old.radius != radius;
}

/// Vincula pelo cubit do quadro e avisa: aceito, com o desfazer; recusado, o
/// aviso vem do ouvinte de falhas do cubit.
Future<void> linkSkill(
  BuildContext context,
  String name, {
  required String to,
  String? node,
}) async {
  final cubit = context.read<SkillsCubit>();
  final ok = await cubit.link(name, node: node);
  if (!ok || !context.mounted) return;
  showToast(
    context,
    tone: ToastTone.success,
    title: node == null ? '$name vinculada à $to' : '$name vinculada a $to',
    actions: (close) => [
      Button(
        label: 'Desfazer',
        kind: ButtonKind.ghost,
        size: ButtonSize.sm,
        onPressed: () {
          close();
          unawaited(cubit.unlink(name, node: node));
        },
      ),
    ],
  );
}
