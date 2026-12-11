import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_participant.dart';
import 'chat_palette.dart';
import 'chat_rooms.dart';
import 'md_text.dart';
import 'message_frame.dart';

/// O agente ocupado ou esperando você, no fim da conversa, onde viria a resposta: uma linha só,
/// sem balão — o avatar pequeno, o sinal do estado (o giro de quem trabalha, o
/// ponto de quem terminou ou pergunta), "claude está trabalhando" ou "claude
/// está esperando você" e, depois de um ponto, o que ele faz agora.
class ChatActivityBubble extends StatelessWidget {
  const ChatActivityBubble({
    required this.participant,
    this.mentions = const {},
    super.key,
  });

  final ChatParticipantInfo participant;

  /// Os agentes da conversa: o que ele faz agora cita um deles na cor dele.
  final Set<String> mentions;

  static const _avatar = 22.0;

  static const _generic = {
    'trabalhando…',
    'preparando…',
    'em segundo plano',
    'aguardando',
    'terminou',
    'precisa de você',
  };

  /// O verbo do estado, depois do nome.
  String get _doing => switch (participant.activity) {
    'starting' => 'está preparando',
    'retrying' => 'está tentando de novo',
    'background' => 'está em segundo plano',
    'awaiting' => 'está aguardando',
    'waiting' => 'terminou',
    'asking' => 'precisa de você',
    _ => 'está trabalhando',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final signal = activitySignal(c, participant);
    if (signal == null) return const SizedBox.shrink();
    final (glyph, _, _, _) = signal;
    final who = ChatWho(
      id: participant.id,
      address: participant.address,
      isAgent: true,
    );
    final color = ChatPalette.of(c, who);
    // O texto padrão do core repete o verbo ("trabalhando…"): só o que diz
    // algo a mais vai depois do ponto.
    final status = participant.status.trim();
    final extra = _generic.contains(status) ? '' : status;
    final id = participant.id;
    return MessageFrame(
      first: true,
      top: MessageFrame.pieceGap,
      child: Row(
        children: [
          SizedBox(
            width: MessageFrame.avatar,
            child: Center(
              child: Container(
                width: _avatar,
                height: _avatar,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(EgeonRadius.sm),
                ),
                child: Text(
                  id.isEmpty ? '?' : id.characters.first.toUpperCase(),
                  style: EgeonType.caption.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: MessageFrame.avatarGap),
          SizedBox(width: 12, height: 12, child: Center(child: glyph)),
          const SizedBox(width: 8),
          Flexible(
            child: Text.rich(
              key: ValueKey('chat-activity-${participant.activity}'),
              TextSpan(
                children: [
                  TextSpan(
                    text: id,
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  TextSpan(text: ' $_doing'),
                  if (extra.isNotEmpty) ...[
                    const TextSpan(text: ' · '),
                    ...mentionSpans(
                      extra,
                      const TextStyle(),
                      c,
                      mentions,
                      weight: FontWeight.w600,
                    ),
                  ],
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.small.copyWith(
                color: participant.activity == 'asking'
                    ? c.attention
                    : c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Quem terminou ou pergunta: a última linha do balão da última fala dele,
/// dentro dele — o ponto verde e "terminou" (some no primeiro clique no chat,
/// como no canvas) ou o laranja e "precisa de você".
class ChatWaitingMark extends StatelessWidget {
  const ChatWaitingMark({required this.participant, super.key});

  final ChatParticipantInfo participant;

  static bool applies(ChatParticipantInfo p) =>
      p.activity == 'waiting' || p.activity == 'asking';

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final signal = activitySignal(c, participant);
    if (signal == null) return const SizedBox.shrink();
    final (glyph, _, _, _) = signal;
    final asking = participant.activity == 'asking';
    final status = participant.status.trim();
    final extra = !asking || ChatActivityBubble._generic.contains(status)
        ? ''
        : status;
    return Row(
      children: [
        SizedBox(width: 12, height: 12, child: Center(child: glyph)),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            asking
                ? 'precisa de você${extra.isEmpty ? '' : ' · $extra'}'
                : 'terminou',
            key: ValueKey('chat-waiting-${participant.activity}'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(
              color: asking ? c.attention : c.success,
              fontWeight: FontWeight.w500,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    );
  }
}
