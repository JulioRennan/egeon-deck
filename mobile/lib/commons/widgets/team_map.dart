import 'dart:math' as math;

import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import 'people.dart';
import 'stage.dart';

/// Os tamanhos do mapa: numa escolha, num cartão da biblioteca e na página.
enum MapSize {
  choice(
    team: (height: 118, face: 36, across: 90 / 174, top: 26, bottom: 26),
    pair: (height: 118, face: 44, across: 70 / 174, top: 59, bottom: 59),
  ),
  card(
    team: (height: 142, face: 46, across: 190 / 358, top: 36, bottom: 30),
    pair: (height: 108, face: 52, across: 138 / 358, top: 54, bottom: 54),
  ),
  page(
    team: (height: 268, face: 72, across: 210 / 390, top: 52, bottom: 54),
    pair: (height: 180, face: 72, across: 150 / 390, top: 90, bottom: 90),
  );

  const MapSize({required this.team, required this.pair});

  final MapShape team;

  /// Um ou dois: rostos maiores e mais juntos.
  final MapShape pair;
}

/// [across] é a fração da largura entre o primeiro e o último; [top] e [bottom],
/// da borda ao centro de quem está mais em cima e mais embaixo.
typedef MapShape = ({
  double height,
  double face,
  double across,
  double top,
  double bottom,
});

/// O time de um template no palco: cada rosto no lugar que tem no canvas e a
/// linha de quem aciona quem.
class TeamMap extends StatelessWidget {
  const TeamMap(this.template, {required this.size, this.edge = 0, super.key});

  final BenchTemplate template;
  final MapSize size;

  /// O fio do cartão em volta, que conta na largura.
  final double edge;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final crew = template.crew;
    final shape = crew.length > 2 ? size.team : size.pair;
    final (:height, :face, across: _, top: _, bottom: _) = shape;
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
            final spots = _spots(crew, shape, box.maxWidth + edge * 2);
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
                          ? _shell(c, face)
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

  Widget _shell(EgeonColors c, double face) => Container(
    width: face,
    height: face,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: c.steel,
      borderRadius: BorderRadius.circular(EgeonRadius.lg),
    ),
    child: EgIcon.scaled(
      EgIcons.terminal,
      dimension: face > 60 ? 30 : 22,
      color: c.textSecondary,
    ),
  );

  /// O centro de cada um: o desenho do canvas encolhido até caber, sem
  /// aumentar a distância de quem já está perto.
  static Map<String, Offset> _spots(
    List<TemplateCard> crew,
    MapShape shape,
    double width,
  ) {
    if (crew.isEmpty) return const {};
    final centers = [for (final card in crew) card.frame.center];
    final xs = centers.map((p) => p.dx);
    final ys = centers.map((p) => p.dy);
    final left = xs.reduce(math.min);
    final top = ys.reduce(math.min);
    final wide = xs.reduce(math.max) - left;
    final tall = ys.reduce(math.max) - top;
    final across = width * shape.across;
    final down = shape.height - shape.top - shape.bottom;
    return {
      for (final (i, card) in crew.indexed)
        card.id: Offset(
          wide < 1
              ? width / 2
              : (width - across) / 2 + (centers[i].dx - left) / wide * across,
          tall < 1
              ? shape.height / 2
              : shape.top + (centers[i].dy - top) / tall * down,
        ),
    };
  }
}

Persona personaOf(TemplateCard card) =>
    Persona(card.id, avatar: card.avatar, color: card.color);

/// A cor que ilumina o palco: a do primeiro ou, num time com maestro, a de quem
/// fecha o trabalho.
Color glowOf(EgeonColors c, BenchTemplate template) {
  final agents = template.crew.where((card) => card.kind == NodeKind.agent);
  final led = agents.any((card) => card.maestro);
  final crew = agents.where((card) => !card.maestro);
  final lit = led ? crew.lastOrNull : crew.firstOrNull;
  return lit == null ? c.textSecondary : personaOf(lit).tint(c);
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
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2;
    for (final (a, b) in lines) {
      canvas.drawLine(a, b, base);
      final way = b - a;
      final step = way / way.distance;
      for (var at = 0.0; at < way.distance; at += 20) {
        canvas.drawLine(
          a + step * at,
          a + step * math.min(at + 6, way.distance),
          dash,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LinksPainter old) =>
      old.color != color || old.lines != lines;
}
