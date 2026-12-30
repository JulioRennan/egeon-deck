import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import 'people.dart';
import 'screen.dart';
import 'stage.dart';

/// O topo de uma ficha: o personagem grande no palco, que vai até a borda de
/// cima da tela, com voltar e uma ação por cima.
class PortraitStage extends StatelessWidget {
  const PortraitStage({
    required this.who,
    this.activity,
    this.height = 252,
    this.figure = 192,
    this.action,
    super.key,
  });

  final Persona who;
  final String? activity;

  /// A altura com a borda segura de 47 do design; com outra, cresce junto.
  final double height;
  final double figure;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = who.tint(c);
    final safe = MediaQuery.viewPaddingOf(context).top;
    return DecoratedBox(
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: color.withValues(alpha: 0.35)),
        ),
      ),
      child: Stage(
        glow: color,
        at: const Offset(0.5, 0.78),
        strength: 0.34,
        child: SizedBox(
          height: height + (safe - 47).clamp(-27, 40),
          width: double.infinity,
          child: Stack(
            children: [
              Align(
                alignment: Alignment.bottomCenter,
                child: Figure(who, size: figure, activity: activity),
              ),
              Positioned(
                left: 6,
                top: safe + 3,
                child: TouchIcon(
                  EgIcons.chevronLeft,
                  key: const ValueKey('back'),
                  label: 'Voltar',
                  color: c.textPrimary,
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              if (action case final action?)
                Positioned(right: 6, top: safe + 3, child: action),
            ],
          ),
        ),
      ),
    );
  }
}
