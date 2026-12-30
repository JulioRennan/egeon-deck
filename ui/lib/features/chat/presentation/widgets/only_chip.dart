import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

/// "Só a conversa com claude ×": o aviso de que há mensagens fora da tela, e o
/// caminho de volta.
class OnlyChip extends StatelessWidget {
  const OnlyChip({required this.agent, required this.onClear, super.key});

  final String agent;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Center(
      child: Pressable(
        key: const ValueKey('chat-only'),
        onPressed: onClear,
        semanticLabel: 'Mostrar a conversa toda',
        builder: (context, s) => Container(
          height: EgeonSize.controlSm,
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3),
          decoration: BoxDecoration(
            color: s.hovered ? c.steelActive : c.steel,
            borderRadius: BorderRadius.circular(EgeonRadius.full),
            boxShadow: EgeonShadow.float,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: EgeonSpace.s2,
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Só a conversa com '),
                    TextSpan(
                      text: ChatPeople.nameOf(context, agent),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: ChatPalette.ofId(context, agent),
                      ),
                    ),
                  ],
                ),
                style: EgeonType.small.copyWith(
                  color: c.textPrimary,
                  decoration: TextDecoration.none,
                ),
              ),
              EgIcon(EgIcons.x, size: EgeonSize.iconSm, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
