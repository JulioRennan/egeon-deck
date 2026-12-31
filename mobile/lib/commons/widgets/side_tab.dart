import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../touch_type.dart';
import 'screen.dart';

/// Um lado de uma tela, no cabeçalho: a conversa, o canvas, a prévia.
class SideTab extends StatelessWidget {
  const SideTab({
    required this.icon,
    required this.label,
    required this.on,
    required this.onPressed,
    this.count = 0,
    this.asks = false,
    super.key,
  });

  final EgIconData icon;

  /// Para o leitor de tela.
  final String label;
  final bool on;
  final VoidCallback onPressed;
  final int count;

  /// O ponto de quem espera você.
  final bool asks;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: on,
    child: Pressable(
      semanticLabel: label,
      onPressed: onPressed,
      builder: (context, s) {
        final c = context.eg;
        final color = on ? c.textPrimary : c.textSecondary;
        return Stack(
          children: [
            Container(
              height: touchTarget,
              constraints: const BoxConstraints(minWidth: touchTarget),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: on || s.pressed ? c.steelActive : EgeonColors.clear,
                borderRadius: BorderRadius.circular(EgeonRadius.md),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  EgIcon.scaled(icon, dimension: 18, color: color),
                  if (count > 0) ...[
                    const SizedBox(width: 6),
                    ExcludeSemantics(
                      child: Text(
                        '$count',
                        style: TouchType.mono(13).copyWith(color: color),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (asks)
              Positioned(
                key: const ValueKey('chat-asks'),
                right: 7,
                top: 8,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: c.attention,
                    boxShadow: [BoxShadow(color: c.obsidian, spreadRadius: 2)],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}
