import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import 'chat_meta.dart';
import 'chat_palette.dart';
import 'md_text.dart';

/// A linha de status da resposta ao vivo: o spinner e o que o agente faz agora;
/// o ponto laranja que pulsa, e sem spinner, quando é ele quem espera por você.
class StatusLine extends StatelessWidget {
  const StatusLine({
    required this.live,
    this.name,
    this.mentions = const {},
    super.key,
  });

  final ChatLive live;

  /// Os agentes da conversa: "consultando o rev…" pinta o rev na cor dele.
  final Set<String> mentions;

  /// Na resposta de "digitando" o agente ainda não tem cabeçalho.
  final ChatWho? name;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final asking = live is LiveAsking;
    final line = Row(
      children: [
        if (asking)
          const StatusDot(Status.attention, animated: true)
        else
          const Spinner(size: 12),
        const SizedBox(width: EgeonSpace.s2),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: mentionSpans(
                live.label,
                const TextStyle(),
                context,
                mentions,
                weight: FontWeight.w600,
              ),
            ),
            key: const ValueKey('chat-status'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(
              color: asking ? c.attention : c.textSecondary,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ],
    );
    if (name == null) return line;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(name!.id, style: speakerStyle(ChatPalette.of(context, name!))),
        const SizedBox(height: 6),
        line,
      ],
    );
  }
}
