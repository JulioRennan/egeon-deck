import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_tokens.dart';
import '../../theme/egeon_type.dart';
import 'eg/identity.dart';
import 'eg/pressable.dart';

/// As 12 cores de identidade do DS para escolher uma, com o [label] em cima.
class IdentityTints extends StatelessWidget {
  const IdentityTints({
    required this.label,
    required this.chosen,
    required this.onPicked,
    this.flat = false,
    super.key,
  });

  /// Num diálogo `carbon`, com o rótulo das telas novas.
  final bool flat;

  final String label;

  final Identity chosen;
  final ValueChanged<Identity> onPicked;

  static const _size = 24.0;

  static const _byHue = [
    Identity.sky,
    Identity.slate,
    Identity.iris,
    Identity.orchid,
    Identity.mauve,
    Identity.rose,
    Identity.clay,
    Identity.sand,
    Identity.olive,
    Identity.moss,
    Identity.jade,
    Identity.teal,
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: EgeonType.caption.copyWith(
            letterSpacing: 0,
            height: flat ? 17 / 12 : null,
            fontWeight: flat ? FontWeight.w400 : null,
            color: flat ? EgeonColors.label : c.textMuted,
            decoration: TextDecoration.none,
          ),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: EgeonSpace.s2,
          runSpacing: EgeonSpace.s2,
          children: [
            for (final tint in flat ? _byHue : Identity.values)
              Semantics(
                selected: tint == chosen,
                child: Pressable(
                  key: ValueKey('tint-${tint.name}'),
                  onPressed: () => onPicked(tint),
                  semanticLabel: tint.name,
                  builder: (context, state) => Container(
                    width: _size,
                    height: _size,
                    decoration: BoxDecoration(
                      color: tint.color(c),
                      shape: BoxShape.circle,
                      // O aro da escolhida se descola do disco por um vão na
                      // cor do diálogo, como no desenho.
                      boxShadow: tint == chosen
                          ? [
                              BoxShadow(color: tint.color(c), spreadRadius: 4),
                              BoxShadow(
                                color: flat ? c.carbon : c.graphite,
                                spreadRadius: 2,
                              ),
                            ]
                          : state.hovered
                          ? [BoxShadow(color: c.lineHover, spreadRadius: 2)]
                          : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// O título de um grupo de figuras, com quantas ele tem.
class PickerGroupTitle extends StatelessWidget {
  const PickerGroupTitle(this.title, {required this.count, super.key});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.caption.copyWith(
      letterSpacing: 0,
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    return Text.rich(
      TextSpan(
        text: title,
        style: style.copyWith(
          color: c.textSecondary,
          fontWeight: FontWeight.w600,
        ),
        children: [TextSpan(text: '  $count', style: style)],
      ),
    );
  }
}
