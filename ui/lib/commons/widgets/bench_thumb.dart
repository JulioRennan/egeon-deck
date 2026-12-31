import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../utils/agent_avatar.dart';
import '../utils/agent_identity.dart';
import 'agent_avatar.dart';
import 'eg/eg_icon.dart';
import '../../core/domain/entities/workbench_node.dart';
import '../../theme/egeon_colors.dart';

import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';

/// A miniatura de uma bancada ou de um template: os agentes (o retrato, na cor
/// deles) e os terminais, no lugar que têm no canvas, com as ligações entre
/// eles.
class BenchThumb extends StatelessWidget {
  const BenchThumb({
    required this.cards,
    required this.links,
    required this.color,
    required this.size,
    super.key,
  });

  /// Só agentes e terminais.
  final List<TemplateCard> cards;
  final List<EdgeLink> links;

  /// A cor do brilho e da borda.
  final Color color;
  final Size size;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final short = size.shortestSide;
    final dot = math.max(17.0, (short * 0.2).roundToDouble());
    final radius = BorderRadius.circular(math.max(6, short * 0.12));
    final spots = cards.isEmpty
        ? const <Offset>[]
        : thumbSpots([for (final card in cards) card.frame], size, dot);
    final at = {for (final (i, card) in cards.indexed) card.id: spots[i]};
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: radius,
        child: Container(
          width: size.width,
          height: size.height,
          color: c.obsidian,
          foregroundDecoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: CustomPaint(
            painter: _BackdropPainter(
              glow: color.withValues(alpha: 0.14),
              dots: EgeonColors.overlay8,
              step: math.max(6, (dot * 0.7).roundToDouble()),
              wire: c.accent.withValues(alpha: 0.55),
              wires: [
                for (final link in links)
                  if ((at[link.a], at[link.b]) case (final a?, final b?))
                    (a, b),
              ],
            ),
            child: cards.isEmpty
                ? Center(
                    child: EgIcon.scaled(
                      EgIcons.plus,
                      dimension: short * 0.4,
                      color: c.textDisabled,
                    ),
                  )
                : Stack(
                    children: [
                      for (final (i, at) in spots.indexed)
                        Positioned(
                          left: at.dx - dot / 2,
                          top: at.dy - dot / 2,
                          child: _Dot(cards[i], size: dot),
                        ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// O centro de cada nó na miniatura. O conjunto ocupa a caixa nos dois
/// sentidos, com a folga de uma bolinha de [dot]; quem está quase alinhado
/// continua quase alinhado, porque a distância de um card nunca passa de
/// metade da caixa.
List<Offset> thumbSpots(List<Rect> frames, Size size, double dot) {
  final centers = [for (final frame in frames) frame.center];
  final all = centers.fold(
    centers.first & Size.zero,
    (area, at) => area.expandToInclude(at & Size.zero),
  );
  double scale(double room, double spread, Iterable<double> cards) {
    final card = cards.reduce((a, b) => a + b) / frames.length;
    return math.min(room / math.max(1, spread), room / 2 / math.max(1, card));
  }

  final x = scale(
    size.width - dot * 1.5,
    all.width,
    frames.map((f) => f.width),
  );
  final y = scale(
    size.height - dot * 1.5,
    all.height,
    frames.map((f) => f.height),
  );
  final middle = size.center(Offset.zero);
  return [for (final at in centers) middle + (at - all.center).scale(x, y)];
}

class _Dot extends StatelessWidget {
  const _Dot(this.card, {required this.size});

  final TemplateCard card;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    // O anel da cor do fundo separa as bolinhas que se encostam.
    final ring = [BoxShadow(color: c.obsidian, spreadRadius: 1)];
    if (card.kind == NodeKind.shell) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: c.steel,
          borderRadius: BorderRadius.circular(size / 4),
          boxShadow: ring,
        ),
        child: EgIcon.scaled(
          EgIcons.terminal,
          dimension: size * 0.6,
          color: c.textSecondary,
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color.alphaBlend(
          agentIdentity(
            card.id,
            chosen: card.color,
          ).color(c).withValues(alpha: 0.33),
          c.obsidian,
        ),
        boxShadow: ring,
      ),
      child: ClipOval(
        child: AgentAvatar(
          agentAvatar(card.id, chosen: card.avatar),
          size: size,
        ),
      ),
    );
  }
}

/// O brilho no canto, a grade de pontos do canvas e as ligações.
class _BackdropPainter extends CustomPainter {
  const _BackdropPainter({
    required this.glow,
    required this.dots,
    required this.step,
    required this.wire,
    required this.wires,
  });

  final Color glow;
  final Color dots;
  final double step;

  /// A cor das ligações e as duas pontas de cada uma.
  final Color wire;
  final List<(Offset, Offset)> wires;

  @override
  void paint(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final paint = Paint()..color = dots;
    for (var x = step / 2; x < size.width; x += step) {
      for (var y = step / 2; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 0.5, paint);
      }
    }
    canvas.drawRect(
      area,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.6),
          radius: 1,
          colors: [glow, glow.withValues(alpha: 0)],
        ).createShader(area),
    );
    final line = Paint()
      ..color = wire
      ..strokeWidth = 1;
    for (final (a, b) in wires) {
      canvas.drawLine(a, b, line);
    }
  }

  @override
  bool shouldRepaint(_BackdropPainter old) =>
      old.glow != glow ||
      old.dots != dots ||
      old.step != step ||
      old.wire != wire ||
      !listEquals(old.wires, wires);
}
