import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/motion_clock.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/voice_conversation.dart';

/// A esfera da conversa: um céu que anda devagar à sua espera, cresce com quem
/// fala, encolhe e gira enquanto o agente pensa. Cinza no mudo, na falha e
/// enquanto o microfone abre, com um anel girando em volta.
/// Parada com "reduzir movimento": aí quem diz o estado é a legenda.
class VoiceOrb extends StatelessWidget {
  const VoiceOrb({required this.phase, this.muted = false, super.key});

  final VoicePhase phase;
  final bool muted;

  static const size = 92.0;

  /// A folga em volta, para ela crescer sem empurrar nada.
  static const box = 112.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final loading = phase == VoicePhase.loading;
    final off =
        loading ||
        phase == VoicePhase.failed ||
        (muted && phase == VoicePhase.listening);
    final still = off || MediaQuery.disableAnimationsOf(context);
    final scale = switch (phase) {
      VoicePhase.hearing => 1.08,
      VoicePhase.speaking => 1.02,
      VoicePhase.thinking || VoicePhase.loading => 0.86,
      _ => 0.96,
    };
    return SizedBox.square(
      dimension: box,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (loading)
            RepaintBoundary(
              key: const ValueKey('voice-loading'),
              child: RotationTransition(
                turns: MotionClock.cycle(EgeonMotion.spin),
                child: CustomPaint(
                  size: const Size.square(size + 8),
                  painter: _RingPainter(c.running),
                ),
              ),
            ),
          AnimatedScale(
            scale: off ? 0.86 : scale,
            duration: egDuration(context, EgeonMotion.base),
            curve: Curves.easeOutCubic,
            child: RepaintBoundary(
              child: CustomPaint(
                size: const Size.square(size),
                painter: _OrbPainter(
                  clock: still ? null : MotionClock.cycle(_cycle),
                  phase: phase,
                  deep: off ? c.steel : c.primary,
                  sky: off ? c.steelActive : c.running,
                  cloud: off ? c.textMuted : c.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _cycle = Duration(seconds: 12);
}

/// O anel do preparo: um terço de volta sobre um trilho apagado.
class _RingPainter extends CustomPainter {
  _RingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 3.0;
    final ring = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawOval(ring, paint..color = color.withValues(alpha: 0.22))
      ..drawArc(ring, 0, 2 * math.pi / 3, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color;
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.clock,
    required this.phase,
    required this.deep,
    required this.sky,
    required this.cloud,
  }) : super(repaint: clock);

  final Animation<double>? clock;
  final VoicePhase phase;
  final Color deep;
  final Color sky;
  final Color cloud;

  /// Cada nuvem: onde fica, o tamanho e o quanto cobre.
  static const _clouds = [
    (dx: 0.18, dy: 0.30, radius: 0.46, alpha: 0.95),
    (dx: -0.24, dy: 0.40, radius: 0.36, alpha: 0.75),
    (dx: 0.34, dy: -0.02, radius: 0.30, alpha: 0.65),
    (dx: -0.06, dy: 0.02, radius: 0.24, alpha: 0.50),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // As voltas por ciclo são inteiras, para a repetição não dar um salto.
    final t = (clock?.value ?? 0) * 2 * math.pi;
    final turns = switch (phase) {
      VoicePhase.thinking || VoicePhase.loading => 4,
      _ => 1,
    };
    final voice = switch (phase) {
      VoicePhase.hearing || VoicePhase.speaking when clock != null =>
        (math.sin(t * 17) + math.sin(t * 11 + 1) + math.sin(t * 7 + 2)) / 3,
      _ => math.sin(t * 3) * 0.3,
    };
    final center = size.center(Offset.zero);
    final radius = size.width / 2 * (0.97 + 0.05 * voice);
    final ball = Rect.fromCircle(center: center, radius: radius);
    canvas
      ..save()
      ..clipPath(Path()..addOval(ball));
    canvas.drawRect(
      ball,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [deep, sky, Color.lerp(sky, cloud, 0.7)!],
          stops: const [0, 0.55, 1],
        ).createShader(ball),
    );
    for (final (i, puff) in _clouds.indexed) {
      final swing = i.isEven ? 1 : -1;
      final at =
          center +
          Offset(
                puff.dx + 0.16 * math.sin(t * turns * swing + i * 1.9),
                puff.dy + 0.10 * math.cos(t * turns + i * 2.3) - 0.10 * voice,
              ) *
              radius *
              1.3;
      final blob = Rect.fromCircle(
        center: at,
        radius: radius * puff.radius * 2 * (1 + 0.12 * voice),
      );
      canvas.drawOval(
        blob,
        Paint()
          ..shader = RadialGradient(
            colors: [
              cloud.withValues(alpha: puff.alpha),
              cloud.withValues(alpha: puff.alpha * 0.45),
              cloud.withValues(alpha: 0),
            ],
            stops: const [0, 0.45, 1],
          ).createShader(blob),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.clock != clock ||
      old.phase != phase ||
      old.deep != deep ||
      old.sky != sky ||
      old.cloud != cloud;
}
