import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import 'chat_meta.dart';
import 'chat_palette.dart';
import 'message_images.dart';
import 'status_line.dart';
import 'step_rail.dart';

/// A conversa entre agentes: uma linha como a capa dos passos e, aberta, cada
/// mensagem no trilho — quem para quem, a hora e o texto em duas linhas.
class ConversationView extends StatelessWidget {
  const ConversationView({
    required this.block,
    required this.onToggle,
    super.key,
  });

  final ConversationBlock block;

  /// O id da conversa abre e fecha; o de uma mensagem, o "ver mais" dela.
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      // No balão próprio não há cabeçalho acima dizendo de quem ele é.
      if (block.ownBubble)
        Padding(
          padding: const EdgeInsets.only(bottom: EgeonSpace.s1),
          child: Text(
            block.from.id,
            style: speakerStyle(ChatPalette.of(context.eg, block.from)),
          ),
        ),
      _Cover(block: block, onToggle: onToggle),
      if (block.open)
        Padding(
          padding: const EdgeInsets.only(top: EgeonSpace.s05),
          child: StepRail(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final message in block.messages)
                  _Message(
                    key: ValueKey(message.id),
                    message: message,
                    onToggle: onToggle,
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.block, required this.onToggle});

  final ConversationBlock block;
  final ValueChanged<String> onToggle;

  /// O que a linha diz enquanto alguém da troca ainda não entregou.
  String? get _ongoing {
    if (!block.ongoing) return null;
    final live = block.live;
    if (live == null) return 'em andamento';
    final by = block.liveBy;
    return by == null ? live.label : '$by: ${live.label}';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final ongoing = _ongoing;
    final asking = block.ongoing && block.live is LiveAsking;
    return Pressable(
      onPressed: () => onToggle(block.id),
      semanticLabel: [block.summary, ?ongoing].join(', '),
      builder: (context, s) {
        final color = s.hovered ? c.textPrimary : c.textSecondary;
        return Padding(
          key: const ValueKey('conversation-cover'),
          padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s05),
          child: Row(
            children: [
              if (asking) ...[
                const StatusDot(Status.attention, animated: true),
                const SizedBox(width: EgeonSpace.s2),
              ] else if (block.ongoing && block.live != null) ...[
                const Spinner(size: 12),
                const SizedBox(width: EgeonSpace.s2),
              ],
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: block.summary),
                      if (ongoing != null)
                        TextSpan(
                          text: ' · $ongoing',
                          style: TextStyle(color: asking ? c.attention : null),
                        ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.body.copyWith(
                    color: color,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              const SizedBox(width: EgeonSpace.s1),
              AnimatedRotation(
                turns: block.open ? 0.25 : 0,
                duration: EgeonMotion.fast,
                child: EgIcon(EgIcons.chevronRight, size: 14, color: color),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.message, required this.onToggle, super.key});

  final ConversationMessage message;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final live = message.live;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Flexible(
                child: AgentPair(from: message.from, to: message.to),
              ),
              const SizedBox(width: EgeonSpace.s2),
              Text(clockOf(message.at), style: metaMono(c)),
            ],
          ),
          const SizedBox(height: EgeonSpace.s05),
          // Entre agentes, só a pastilha, sem prévia.
          if (message.images > 0)
            MessageImages(
              paths: const [],
              count: message.images,
              below: message.text.isNotEmpty,
            ),
          if (message.text.isNotEmpty)
            _ClampedText(
              text: message.text,
              full: message.full,
              onToggle: () => onToggle(message.id),
            ),
          if (live != null)
            Padding(
              padding: const EdgeInsets.only(top: EgeonSpace.s1),
              child: StatusLine(live: live),
            ),
        ],
      ),
    );
  }
}

/// O texto em duas linhas, com "ver mais" só quando não cabe nelas — o que
/// depende da largura, e por isso é a tela que mede.
class _ClampedText extends StatelessWidget {
  const _ClampedText({
    required this.text,
    required this.full,
    required this.onToggle,
  });

  final String text;
  final bool full;
  final VoidCallback onToggle;

  static const lines = 2;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = DefaultTextStyle.of(context).style.merge(
      EgeonType.small.copyWith(
        color: c.textSecondary,
        decoration: TextDecoration.none,
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          maxLines: lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final cut = painter.didExceedMaxLines;
        painter.dispose();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              maxLines: full ? null : lines,
              overflow: full ? null : TextOverflow.ellipsis,
              style: style,
            ),
            if (cut) _More(full: full, onPressed: onToggle),
          ],
        );
      },
    );
  }
}

class _More extends StatelessWidget {
  const _More({required this.full, required this.onPressed});

  final bool full;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final label = full ? 'ver menos' : 'ver mais';
    return Pressable(
      onPressed: onPressed,
      semanticLabel: label,
      builder: (context, s) => Padding(
        padding: const EdgeInsets.only(top: EgeonSpace.s05),
        child: Text(
          label,
          style: EgeonType.small.copyWith(
            fontWeight: FontWeight.w600,
            color: s.hovered ? c.textPrimary : c.accent,
            decoration: TextDecoration.none,
          ),
        ),
      ),
    );
  }
}

/// "front para back": os dois nomes na cor de cada um, ligados por uma
/// palavra em vez de seta. Sem destinatário ([to] vazio), só quem mandou.
class AgentPair extends StatelessWidget {
  const AgentPair({required this.from, required this.to, super.key});

  final String from;
  final String to;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    TextStyle name(String id) =>
        TextStyle(color: ChatPalette.ofId(c, id), fontWeight: FontWeight.w600);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: from, style: name(from)),
          if (to.isNotEmpty) ...[
            TextSpan(
              text: ' para ',
              style: TextStyle(color: c.textSecondary),
            ),
            TextSpan(text: to, style: name(to)),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: EgeonType.small.copyWith(decoration: TextDecoration.none),
    );
  }
}
