import 'package:flutter/widgets.dart';

import '../utils/skill_items.dart';
import 'eg/eg_icon.dart';
import 'eg/identity.dart';
import '../../theme/egeon_colors.dart';

import 'package:egeon_client/features/skills/domain/entities/skill_look.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';

final _figures = Expando<Map<String, SkillFigure>>();

/// O item e a cor de cada skill do [board]: os escolhidos ou os automáticos,
/// sem dois automáticos iguais. As da biblioteca, que são as mesmas em toda
/// bancada, escolhem antes das de fora: assim o item delas não muda de uma
/// bancada para outra.
SkillFigure skillFigure(SkillsBoard board, String name) =>
    (_figures[board] ??= _assign(board))[name] ?? autoSkillFigure(name);

/// Um item que nenhuma skill do [board] usa, para a que vai nascer.
SkillFigure freeSkillFigure(SkillsBoard board) => autoSkillFigure(
  'nova-${board.library.length}',
  taken: {for (final s in board.library) skillFigure(board, s.name).item},
);

Map<String, SkillFigure> _assign(SkillsBoard board) {
  final all = <String, SkillFigure>{};
  final auto = <String>[];
  for (final own in [true, false]) {
    for (final s in board.library) {
      if (s.editable != own || all.containsKey(s.name)) continue;
      // Item que este app não conhece (gravado por um mais novo) vira
      // automático.
      if (s.look case final look? when skillItems.containsKey(look.item)) {
        all[s.name] = (item: look.item, color: Identity.fromName(look.color));
      } else if (!auto.contains(s.name)) {
        auto.add(s.name);
      }
    }
  }
  final taken = {for (final f in all.values) f.item};
  for (final name in auto) {
    final figure = autoSkillFigure(name, taken: taken);
    all[name] = figure;
    taken.add(figure.item);
  }
  return all;
}

extension SkillFigureLook on SkillFigure {
  SkillLook get look => SkillLook(item: item, color: color.name);
}

/// Só o desenho do item, sem a caixa: nas fileiras miúdas e no escolher.
class SkillItemImage extends StatelessWidget {
  const SkillItemImage(this.item, {required this.size, super.key});

  final String item;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/skill_items/$item.png',
    package: 'egeon_ds',
    width: size,
    height: size,
    // 128 px reduzidos: sem isto o pixel art serrilha.
    filterQuality: FilterQuality.medium,
    gaplessPlayback: true,
    excludeFromSemantics: true,
  );
}

/// A skill como item de inventário: o desenho numa caixa na cor dela. [off],
/// cinza e apagada; [global], com o globo no canto.
class SkillItem extends StatelessWidget {
  const SkillItem(
    this.figure, {
    required this.size,
    this.off = false,
    this.global = false,
    this.badge,
    this.badgeIcon,
    this.badgeEdge,
    this.border,
    this.surface,
    super.key,
  });

  final SkillFigure figure;
  final double size;
  final bool off;
  final bool global;

  /// O tamanho do globo; nulo, proporcional ao item.
  final double? badge;

  /// O globo dentro dele e quanto ele sobra do item; nulos, proporcionais.
  final double? badgeIcon;
  final double? badgeEdge;

  /// A espessura do fio; nula, proporcional ao item.
  final double? border;

  /// A cor de trás, que recorta o globo; nula, a dos cartões.
  final Color? surface;

  static double radiusOf(double size) => (size * 0.27).roundToDouble();

  static const _gray = ColorFilter.matrix([
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ]);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = figure.color.color(c);
    final Widget image = SkillItemImage(
      figure.item,
      size: (size * 0.8).roundToDouble(),
    );
    final box = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: off ? c.carbon : color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(radiusOf(size)),
        border: Border.all(
          color: off ? c.line : color.withValues(alpha: 0.45),
          width: border ?? (size > 60 ? 2 : 1.5),
        ),
      ),
      child: off
          ? Opacity(
              opacity: 0.45,
              child: ColorFiltered(colorFilter: _gray, child: image),
            )
          : image,
    );
    if (!global) return box;
    final edge = -(badgeEdge ?? (size <= 34 ? 5.0 : 4.0));
    return Stack(
      clipBehavior: Clip.none,
      children: [
        box,
        Positioned(
          right: edge,
          bottom: edge,
          child: GlobalBadge(
            size: badge ?? (size * 0.4).roundToDouble().clamp(13, 28),
            icon: badgeIcon,
            off: off,
            surface: surface,
          ),
        ),
      ],
    );
  }
}

/// O globo das skills globais, no canto do item e na legenda.
class GlobalBadge extends StatelessWidget {
  const GlobalBadge({
    required this.size,
    this.icon,
    this.off = false,
    this.ringed = true,
    this.surface,
    super.key,
  });

  final double size;
  final double? icon;

  /// O aro que o descola do item.
  final bool ringed;

  /// A cor desse aro; nula, a dos cartões.
  final Color? surface;
  final bool off;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: off ? c.line : c.accent,
        boxShadow: ringed
            ? [BoxShadow(color: surface ?? c.graphite, spreadRadius: 2)]
            : null,
      ),
      child: EgIcon.scaled(
        EgIcons.globe,
        dimension: icon ?? size - 4,
        color: off ? c.textSecondary : c.onAccent,
      ),
    );
  }
}
