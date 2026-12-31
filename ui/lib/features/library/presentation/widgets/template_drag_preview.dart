import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_avatar.dart';
import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/agent_portrait.dart';
import '../../../../commons/widgets/dashed_ring.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';

/// O template no ar: os nós em miniatura, no arranjo em que vão entrar.
class TemplateDragPreview extends StatelessWidget {
  const TemplateDragPreview(this.template, {super.key});

  final BenchTemplate template;

  static const _pad = 10.0;
  static const _head = 16.0;
  static const _minWidth = 188.0;

  /// O card do desenho tem 160 de largura; um conjunto grande encolhe até
  /// caber em [_room].
  static const _card = 160.0;
  static const _room = Size(320, 260);

  static Rect _area(BenchTemplate template) => template.cards
      .map((card) => card.frame)
      .reduce((all, frame) => all.expandToInclude(frame));

  static double _scale(BenchTemplate template) {
    final all = _area(template);
    final widest = template.cards.map((c) => c.frame.width).reduce(math.max);
    return [
      _card / math.max(1, widest),
      _room.width / math.max(1, all.width),
      _room.height / math.max(1, all.height),
    ].reduce(math.min);
  }

  static Size _inner(BenchTemplate template) => template.cards.isEmpty
      ? Size.zero
      : _area(template).size * _scale(template);

  /// O tamanho da etiqueta, para quem escreve embaixo dela.
  static Size sizeOf(BenchTemplate template) {
    final inner = _inner(template);
    return Size(
      math.max(_minWidth, inner.width) + _pad * 2,
      _pad * 2 + _head + (inner.isEmpty ? 0 : _pad + inner.height),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final size = sizeOf(template);
    final spots = <String, Rect>{};
    if (template.cards.isNotEmpty) {
      final origin = _area(template).topLeft;
      final scale = _scale(template);
      for (final card in template.cards) {
        spots[card.id] =
            (card.frame.topLeft - origin) * scale & card.frame.size * scale;
      }
    }
    final text = EgeonType.small.copyWith(decoration: TextDecoration.none);
    return Transform.rotate(
      angle: -0.026,
      child: SizedBox.fromSize(
        size: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: c.graphite.withValues(alpha: 0.82),
                borderRadius: BorderRadius.circular(EgeonRadius.xl),
                boxShadow: EgeonShadow.drag,
              ),
            ),
            DashedRing(
              color: c.accent.withValues(alpha: 0.6),
              radius: EgeonRadius.xl,
            ),
            Padding(
              padding: const EdgeInsets.all(_pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: _head,
                    child: Row(
                      children: [
                        EgIcon(
                          EgIcons.templates,
                          size: EgIconSize.xs,
                          color: c.accent,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            template.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.copyWith(
                              height: 1,
                              fontWeight: FontWeight.w600,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          ' · +${template.nodes}',
                          style: text.copyWith(
                            height: 1,
                            fontSize: 11,
                            color: c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (spots.isNotEmpty) ...[
                    const SizedBox(height: _pad),
                    Expanded(
                      child: CustomPaint(
                        painter: _WirePainter(
                          color: c.accent.withValues(alpha: 0.6),
                          wires: [
                            for (final link in template.links)
                              if ((spots[link.a], spots[link.b]) case (
                                final a?,
                                final b?,
                              ))
                                (a.center, b.center),
                          ],
                        ),
                        child: Stack(
                          children: [
                            for (final card in template.cards)
                              Positioned.fromRect(
                                rect: spots[card.id]!,
                                child: _Ghost(card),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Um nó em miniatura: a faixa com quem é e um rascunho do conteúdo. Pequeno
/// demais para o nome, fica só a figura.
class _Ghost extends StatelessWidget {
  const _Ghost(this.card);

  final TemplateCard card;

  static const _bar = 26.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.obsidian,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: Border.all(color: c.lineStrong),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final short = box.biggest.shortestSide;
          if (box.maxWidth < 72 || box.maxHeight < _bar) {
            return Center(child: _figure(c, math.min(18, short * 0.7)));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: _bar,
                color: c.carbon,
                padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
                child: Row(
                  children: [
                    _figure(c, 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        card.id,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.monoMeta.copyWith(
                          fontSize: 11,
                          color: card.kind == NodeKind.agent
                              ? agentIdentity(
                                  card.id,
                                  chosen: card.color,
                                ).color(c)
                              : c.textSecondary,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (box.maxHeight >= _bar + 32) ...[
                _line(box.maxWidth * 0.7, top: EgeonSpace.s2),
                _line(box.maxWidth * 0.5, top: 5),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _line(double width, {required double top}) => Container(
    width: width,
    height: 4,
    margin: EdgeInsets.only(left: EgeonSpace.s2, top: top),
    decoration: BoxDecoration(
      color: EgeonColors.overlay8,
      borderRadius: BorderRadius.circular(2),
    ),
  );

  Widget _figure(EgeonColors c, double size) => switch (card.kind) {
    NodeKind.agent => AgentPortrait(
      agentAvatar(card.id, chosen: card.avatar),
      size: size,
      color: agentIdentity(card.id, chosen: card.color).color(c),
    ),
    NodeKind.shell => _icon(c, EgIcons.terminal, size),
    NodeKind.web => _icon(c, EgIcons.globe, size),
    NodeKind.queue => _icon(c, EgIcons.queue, size),
  };

  Widget _icon(EgeonColors c, EgIconData icon, double size) => SizedBox.square(
    dimension: size,
    child: Center(
      child: EgIcon.scaled(icon, dimension: size * 0.7, color: c.textSecondary),
    ),
  );
}

class _WirePainter extends CustomPainter {
  const _WirePainter({required this.color, required this.wires});

  final Color color;
  final List<(Offset, Offset)> wires;

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (final (a, b) in wires) {
      canvas.drawLine(a, b, line);
    }
  }

  @override
  bool shouldRepaint(_WirePainter old) =>
      old.color != color || old.wires != wires;
}
