import 'dart:math' as math;

import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import 'people.dart';
import 'stage.dart';

/// O time de um template no palco: cada rosto no lugar que tem no canvas e a
/// linha de quem aciona quem.
class TeamMap extends StatelessWidget {
  const TeamMap(
    this.template, {
    required this.height,
    required this.face,
    super.key,
  });

  final BenchTemplate template;
  final double height;
  final double face;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final crew = template.crew;
    return Stage(
      glow: glowOf(c, template),
      at: const Offset(0.4, 0.3),
      strength: 0.24,
      ground: c.obsidian,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: LayoutBuilder(
          builder: (context, box) {
            final spots = _spots(crew, Size(box.maxWidth, height));
            return Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _LinksPainter([
                      for (final link in template.links)
                        if ((spots[link.a], spots[link.b]) case (
                          final a?,
                          final b?,
                        ))
                          (a, b),
                    ], c.accent),
                  ),
                ),
                for (final card in crew)
                  if (spots[card.id] case final spot?)
                    Positioned(
                      left: spot.dx - face / 2,
                      top: spot.dy - face / 2,
                      child: card.kind == NodeKind.shell
                          ? _shell(c)
                          : DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: c.obsidian,
                              ),
                              child: RoundFace(
                                personaOf(card),
                                size: face,
                                crown: card.maestro,
                                surface: c.obsidian,
                              ),
                            ),
                    ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _shell(EgeonColors c) => Container(
    width: face,
    height: face,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: c.steel,
      borderRadius: BorderRadius.circular(EgeonRadius.lg),
    ),
    child: EgIcon(EgIcons.terminal, size: face * 0.42, color: c.textSecondary),
  );

  /// O centro de cada um: o desenho do canvas encolhido até caber, sem
  /// aumentar a distância de quem já está perto.
  Map<String, Offset> _spots(List<TemplateCard> crew, Size area) {
    if (crew.isEmpty) return const {};
    final centers = [for (final card in crew) card.frame.center];
    final xs = centers.map((p) => p.dx);
    final ys = centers.map((p) => p.dy);
    final left = xs.reduce(math.min);
    final top = ys.reduce(math.min);
    final wide = xs.reduce(math.max) - left;
    final tall = ys.reduce(math.max) - top;
    final margin = face * 0.75;
    // Dois lado a lado ficam mais juntos do que um time.
    final across = area.width * (crew.length == 2 ? 0.39 : 0.53);
    final down = area.height - margin * 2;
    double at(
      double value,
      double from,
      double span,
      double space,
      double all,
    ) => span < 1 ? all / 2 : (all - space) / 2 + (value - from) / span * space;
    return {
      for (final (i, card) in crew.indexed)
        card.id: Offset(
          at(centers[i].dx, left, wide, across, area.width),
          at(centers[i].dy, top, tall, down, area.height),
        ),
    };
  }
}

Persona personaOf(TemplateCard card) =>
    Persona(card.id, avatar: card.avatar, color: card.color);

/// A cor do primeiro do time, que ilumina o palco; o maestro só coordena.
Color glowOf(EgeonColors c, BenchTemplate template) {
  for (final card in template.crew) {
    if (card.kind == NodeKind.agent && !card.maestro) {
      return personaOf(card).tint(c);
    }
  }
  return c.textSecondary;
}

/// "4 agentes", "1 agente e um terminal".
String crewText(BenchTemplate template) {
  final agents = switch (template.agents) {
    0 => null,
    1 => '1 agente',
    final n => '$n agentes',
  };
  final shells = switch (template.shells) {
    0 => null,
    1 => 'um terminal',
    final n => '$n terminais',
  };
  final all = [?agents, ?shells];
  return all.isEmpty ? 'Sem agentes' : all.join(' e ');
}

class _LinksPainter extends CustomPainter {
  const _LinksPainter(this.lines, this.color);

  final List<(Offset, Offset)> lines;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final base = Paint()
      ..color = color.withValues(alpha: 0.3)
      ..strokeWidth = 2;
    final dash = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (final (a, b) in lines) {
      canvas.drawLine(a, b, base);
      final way = b - a;
      final step = way / way.distance;
      for (var at = 0.0; at < way.distance; at += 16) {
        canvas.drawLine(
          a + step * at,
          a + step * math.min(at + 8, way.distance),
          dash,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LinksPainter old) =>
      old.color != color || old.lines != lines;
}
