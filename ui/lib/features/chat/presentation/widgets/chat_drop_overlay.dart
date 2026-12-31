import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// O que cobre a conversa enquanto um arquivo passa por cima, como no
/// WhatsApp: a conversa escurece, a borda de destaque a contorna e o cartão de
/// vidro no meio diz o que acontece ao soltar.
class ChatDropOverlay extends StatelessWidget {
  const ChatDropOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return ColoredBox(
      key: const ValueKey('chat-drop-overlay'),
      color: c.scrim,
      child: Padding(
        padding: const EdgeInsets.all(EgeonSpace.s4),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: c.accentSoft,
            borderRadius: BorderRadius.circular(EgeonRadius.xl),
            border: Border.all(color: c.accent, width: EgeonBorder.focus),
          ),
          child: Center(
            child: GlassSurface(
              padding: const EdgeInsets.symmetric(
                horizontal: EgeonSpace.s8,
                vertical: EgeonSpace.s6,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EgIcon.scaled(
                    EgIcons.paperclip,
                    dimension: EgeonSpace.s8,
                    color: c.accent,
                  ),
                  const SizedBox(height: EgeonSpace.s3),
                  Text(
                    'Solte para anexar',
                    style: EgeonType.heading.copyWith(
                      color: c.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  const SizedBox(height: EgeonSpace.s1),
                  Text(
                    'Imagens e arquivos vão com a mensagem',
                    style: EgeonType.caption.copyWith(
                      color: c.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
