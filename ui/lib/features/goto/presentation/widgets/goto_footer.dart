import 'package:flutter/widgets.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/kbd.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// O rodapé: as teclas que a paleta atende.
class GotoFooter extends StatelessWidget {
  const GotoFooter({super.key});

  static const height = 36.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final hints = [
      ('↑↓', 'navegar'),
      ('↵', 'abrir'),
      (appShortcutLabel('1–9')!, 'bancada'),
      (usesCommandKey ? '⌥↑↓' : 'Alt+↑↓', 'conversa'),
    ];
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s4),
        // Em janela estreita os últimos saem pela borda em vez de estourar.
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: hints.length,
          separatorBuilder: (_, _) => const SizedBox(width: EgeonSpace.s4),
          itemBuilder: (_, i) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Kbd(hints[i].$1),
              const SizedBox(width: EgeonSpace.s1),
              Text(
                hints[i].$2,
                style: EgeonType.caption.copyWith(
                  fontWeight: FontWeight.w400,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
