import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_participant.dart';
import 'chat_palette.dart';
import 'chat_rooms.dart';
import 'message_frame.dart';

/// O agente ocupado, no fim da conversa, onde viria a resposta: trabalhando, é
/// um balão dele com o giro e o que faz agora, como o "digitando" de um
/// mensageiro; em segundo plano, só a ampulheta e o texto apagado, fora do
/// balão — ele não está respondendo, está esperando algo terminar.
class ChatActivityBubble extends StatelessWidget {
  const ChatActivityBubble({required this.participant, super.key});

  final ChatParticipantInfo participant;

  bool get _waiting =>
      participant.activity == 'background' ||
      participant.activity == 'awaiting';

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final signal = activitySignal(c, participant);
    if (signal == null) return const SizedBox.shrink();
    final (glyph, text, _, _) = signal;
    final line = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(width: 12, height: 12, child: Center(child: glyph)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            text,
            key: ValueKey('chat-activity-${participant.activity}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(
              color: _waiting ? c.textMuted : c.textSecondary,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    );
    final who = ChatWho(
      id: participant.id,
      address: participant.address,
      isAgent: true,
    );
    if (_waiting) {
      return MessageFrame(
        first: true,
        top: MessageFrame.pieceGap,
        child: Padding(
          padding: const EdgeInsets.only(
            left: MessageFrame.avatar + MessageFrame.avatarGap,
          ),
          child: Row(
            children: [
              Text(
                '${participant.id} · ',
                style: EgeonType.small.copyWith(
                  color: ChatPalette.of(c, who),
                  decoration: TextDecoration.none,
                ),
              ),
              Flexible(child: line),
            ],
          ),
        ),
      );
    }
    return BubbleSlice(
      first: true,
      last: true,
      who: participant.id,
      color: ChatPalette.of(c, who),
      child: MessageFrame(
        first: true,
        child: Align(alignment: Alignment.centerLeft, child: line),
      ),
    );
  }
}
