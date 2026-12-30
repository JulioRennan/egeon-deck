import 'dart:math' as math;

import 'package:egeon_ds/commons/widgets/eg/status.dart';
import 'package:egeon_ds/commons/widgets/moving_avatar.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

/// O palco onde os personagens ficam: a grade de pontos do canvas e um foco de
/// luz na cor de quem está nele.
class Stage extends StatelessWidget {
  const Stage({
    required this.glow,
    required this.child,
    this.at = const Offset(0.3, 0.9),
    this.strength = 0.22,
    this.fade = 0.68,
    this.ground,
    super.key,
  });

  /// Nulo, só os pontos.
  final Color? glow;
  final Widget child;

  /// De onde vem a luz, em fração do palco.
  final Offset at;
  final double strength;

  /// Onde a luz acaba, em fração da distância ao canto mais longe.
  final double fade;
  final Color? ground;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _StagePainter(
      glow: glow?.withValues(alpha: strength),
      at: at,
      fade: fade,
      ground: ground,
    ),
    child: child,
  );
}

class _StagePainter extends CustomPainter {
  const _StagePainter({
    required this.glow,
    required this.at,
    required this.fade,
    required this.ground,
  });

  final Color? glow;
  final Offset at;
  final double fade;
  final Color? ground;

  static const _step = 14.0;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(area);
    if (ground case final ground?) {
      canvas.drawRect(area, Paint()..color = ground);
    }
    final dot = Paint()
      ..color = EgeonColors.overlay8
      ..isAntiAlias = true;
    for (var y = _step / 2; y < size.height + 1; y += _step) {
      for (var x = _step / 2; x < size.width + 1; x += _step) {
        canvas.drawCircle(Offset(x, y), 0.9, dot);
      }
    }
    if (glow case final glow?) {
      final center = Offset(size.width * at.dx, size.height * at.dy);
      final reach = Offset(
        math.max(center.dx, size.width - center.dx),
        math.max(center.dy, size.height - center.dy),
      ).distance;
      canvas.drawRect(
        area,
        Paint()
          ..shader = RadialGradient(
            colors: [glow, glow.withValues(alpha: 0)],
            stops: [0, fade],
          ).createShader(Rect.fromCircle(center: center, radius: reach)),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StagePainter old) =>
      old.glow != glow ||
      old.at != at ||
      old.fade != fade ||
      old.ground != ground;
}

/// O elenco que recebe você nas telas vazias.
class Cast extends StatelessWidget {
  const Cast({
    this.sprites = const [
      'd-ferreiro',
      'd-pintora-afro',
      'maestro',
      'gnomo-lupa',
    ],
    this.status = Status.ready,
    this.size = 72,
    super.key,
  });

  final List<String> sprites;
  final Status status;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final sprite in sprites)
          MovingAvatar(
            sprite,
            status: status,
            tint: context.eg.textSecondary,
            size: size,
          ),
      ],
    ),
  );
}
