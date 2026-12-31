import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import 'panel.dart';
import 'people.dart';
import 'stage.dart';

/// Um agente de pé numa faixa, com o que se diz dele ao lado.
class ActorRow extends StatelessWidget {
  const ActorRow({
    required this.who,
    required this.child,
    this.activity,
    this.edge,
    this.glow,
    this.strength = 0.26,
    this.gap = 12,
    this.at = const Offset(0.14, 0.9),
    this.padding = const EdgeInsets.fromLTRB(12, 8, 14, 0),
    this.onPressed,
    this.semanticLabel,
    super.key,
  });

  final Persona who;
  final String? activity;
  final Widget child;
  final Color? edge;

  /// A luz; nula, a cor do agente.
  final Color? glow;
  final double strength;
  final double gap;

  /// De onde vem a luz.
  final Offset at;
  final EdgeInsets padding;
  final VoidCallback? onPressed;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Panel(
    radius: EgeonRadius.xl,
    edge: edge,
    onPressed: onPressed,
    semanticLabel: semanticLabel,
    child: Stage(
      glow: glow ?? who.tint(context.eg),
      at: at,
      strength: strength,
      child: Padding(
        padding: padding,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Figure(who, size: 64, activity: activity),
            SizedBox(width: gap),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 64),
                child: Align(
                  alignment: Alignment.centerLeft,
                  heightFactor: 1,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
