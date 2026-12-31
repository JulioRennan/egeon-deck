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
import 'chat_block_view.dart' show StepTitle;
import 'chat_face.dart';
import 'chat_meta.dart';
import 'chat_palette.dart';
import 'md_text.dart';
import 'message_frame.dart';
import 'message_images.dart';
import 'status_line.dart';
import 'step_rail.dart';
import 'chat_people.dart';

/// A conversa entre agentes: uma linha como a capa dos passos e, aberta, cada
/// mensagem no trilho — quem para quem, a hora e o texto em duas linhas.
class ConversationView extends StatelessWidget {
  const ConversationView({
    required this.block,
    required this.onToggle,
    this.mentions = const {},
    super.key,
  });

  final ConversationBlock block;

  /// Os agentes da conversa, pintados na cor de cada um na capa.
  final Set<String> mentions;

  /// O id da conversa abre e fecha; o de uma mensagem, o "ver mais" dela.
  final ValueChanged<String> onToggle;

  Set<String> get _names => {
    ...mentions,
    ...block.peers,
    block.from.id,
    ?block.liveBy,
  };

  /// Quem da troca trabalha agora e o quê: fica à vista com a conversa
  /// fechada, como a linha de status da bolha.
  (String, ChatLive)? get _working {
    final (by, live) = (block.liveBy, block.live);
    if (!block.ongoing || by == null || live == null) return null;
    return (by, live);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      _Cover(block: block, onToggle: onToggle, mentions: _names),
      if (_working case (final by, final live))
        Padding(
          padding: const EdgeInsets.only(top: EgeonSpace.s05),
          child: _Working(
            by: by,
            client: block.from.id,
            live: live,
            mentions: _names,
          ),
        ),
      if (block.open)
        Padding(
          padding: const EdgeInsets.only(top: EgeonSpace.s1),
          child: _Opened(
            loose: block.ownBubble,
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

/// As mensagens da conversa aberta: no trilho, dentro do balão de quem a
/// acolhe; solta, num balão só delas.
class _Opened extends StatelessWidget {
  const _Opened({required this.loose, required this.child});

  final bool loose;
  final Widget child;

  @override
  Widget build(BuildContext context) => !loose
      ? StepRail(child: child)
      : Align(
          alignment: Alignment.centerLeft,
          child: Container(
            constraints: const BoxConstraints(maxWidth: MessageFrame.maxBubble),
            padding: const EdgeInsets.symmetric(
              horizontal: MessageFrame.bubbleSide,
              vertical: MessageFrame.bubbleEdge,
            ),
            decoration: BoxDecoration(
              color: context.eg.carbon,
              borderRadius: BorderRadius.circular(MessageFrame.corner),
            ),
            child: child,
          ),
        );
}

/// A pílula da conversa: quem está nela, o resumo e a seta.
class _Cover extends StatelessWidget {
  const _Cover({
    required this.block,
    required this.onToggle,
    required this.mentions,
  });

  final ConversationBlock block;
  final ValueChanged<String> onToggle;
  final Set<String> mentions;

  /// O que a linha diz enquanto alguém da troca ainda não entregou.
  String? get _ongoing {
    if (!block.ongoing) return null;
    final live = block.live;
    if (live == null) return 'em andamento';
    // Quem faz o quê vai na linha de baixo ([_Working]).
    return block.liveBy == null ? live.label : null;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final ongoing = _ongoing;
    final asking =
        block.ongoing && block.live is LiveAsking && block.liveBy == null;
    return Pressable(
      onPressed: () => onToggle(block.id),
      semanticLabel: [block.summary, ?ongoing].join(', '),
      builder: (context, s) {
        final color = s.hovered ? c.textPrimary : c.textSecondary;
        return Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: Container(
            key: const ValueKey('conversation-cover'),
            padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
            decoration: BoxDecoration(
              color: c.graphite,
              borderRadius: BorderRadius.circular(EgeonRadius.full),
              border: Border.all(color: c.line),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ChatFaces(
                  {block.from.id, ...block.peers}.toList(),
                  surface: c.graphite,
                ),
                const SizedBox(width: 10),
                if (asking) ...[
                  const StatusDot(Status.attention, animated: true),
                  const SizedBox(width: EgeonSpace.s2),
                ] else if (block.ongoing &&
                    block.live != null &&
                    block.liveBy == null) ...[
                  const Spinner(size: 12),
                  const SizedBox(width: EgeonSpace.s2),
                ],
                Flexible(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        ...mentionSpans(
                          block.summary,
                          const TextStyle(),
                          context,
                          mentions,
                          weight: FontWeight.w600,
                        ),
                        if (ongoing != null)
                          TextSpan(
                            style: TextStyle(
                              color: asking ? c.attention : null,
                            ),
                            children: [
                              const TextSpan(text: ' · '),
                              ...mentionSpans(
                                ongoing,
                                const TextStyle(),
                                context,
                                mentions,
                                weight: FontWeight.w600,
                              ),
                            ],
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.small.copyWith(
                      height: 18 / 13,
                      color: color,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                AnimatedRotation(
                  turns: block.open ? 0.5 : 0,
                  duration: EgeonMotion.fast,
                  child: EgIcon(
                    EgIcons.chevronDown,
                    size: EgIconSize.xs,
                    color: color,
                  ),
                ),
              ],
            ),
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
          if (message.track case final track?)
            Padding(
              padding: const EdgeInsets.only(top: EgeonSpace.s05),
              child: _Track(track: track, onToggle: onToggle),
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

/// "papo está trabalhando para claude · executando cargo test…": quem da troca
/// trabalha, para quem e o que faz agora, com os nomes na cor de cada um.
class _Working extends StatelessWidget {
  const _Working({
    required this.by,
    required this.client,
    required this.live,
    required this.mentions,
  });

  final String by;
  final String client;
  final ChatLive live;
  final Set<String> mentions;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final asking = live is LiveAsking;
    TextSpan name(String id) => TextSpan(
      text: ChatPeople.nameOf(context, id),
      style: TextStyle(
        color: ChatPalette.ofId(context, id),
        fontWeight: FontWeight.w600,
      ),
    );
    return Row(
      key: const ValueKey('conversation-working'),
      children: [
        if (asking)
          const StatusDot(Status.attention, animated: true)
        else
          const Spinner(size: 12),
        const SizedBox(width: EgeonSpace.s2),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                name(by),
                if (asking)
                  const TextSpan(text: ' precisa de você')
                else ...[
                  const TextSpan(text: ' está trabalhando para '),
                  name(client),
                  const TextSpan(text: ' · '),
                  ...mentionSpans(
                    live.label,
                    const TextStyle(),
                    context,
                    mentions,
                    weight: FontWeight.w600,
                  ),
                ],
              ],
            ),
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
  }
}

/// O que o agente fez para responder: a linha recolhida ("Pensou e executou 3
/// comandos ›") e, aberta, cada passo no trilho, como os passos da bolha.
class _Track extends StatelessWidget {
  const _Track({required this.track, required this.onToggle});

  final ConversationTrack track;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Pressable(
          key: ValueKey('track-${track.id}'),
          onPressed: () => onToggle(track.id),
          semanticLabel: track.summary,
          builder: (context, s) {
            final color = s.hovered ? c.textPrimary : c.textMuted;
            return Row(
              children: [
                Flexible(
                  child: Text(
                    track.summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.small.copyWith(
                      color: color,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
                const SizedBox(width: EgeonSpace.s1),
                AnimatedRotation(
                  turns: track.open ? 0.25 : 0,
                  duration: EgeonMotion.fast,
                  child: EgIcon(
                    EgIcons.chevronRight,
                    size: EgIconSize.xs,
                    color: color,
                  ),
                ),
              ],
            );
          },
        ),
        if (track.open)
          Padding(
            padding: const EdgeInsets.only(top: EgeonSpace.s05),
            child: StepRail(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final step in track.steps)
                    StepTitle(text: step.text, open: false, error: step.error),
                ],
              ),
            ),
          ),
      ],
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
    TextStyle name(String id) => TextStyle(
      color: ChatPalette.ofId(context, id),
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: ChatPeople.nameOf(context, from), style: name(from)),
          if (to.isNotEmpty) ...[
            TextSpan(
              text: ' para ',
              style: TextStyle(color: c.textSecondary),
            ),
            TextSpan(text: ChatPeople.nameOf(context, to), style: name(to)),
          ],
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: EgeonType.small.copyWith(decoration: TextDecoration.none),
    );
  }
}
