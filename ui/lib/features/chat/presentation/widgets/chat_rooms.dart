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
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

/// As conversas da bancada, embaixo dela na coluna das bancadas (v4): a Geral
/// (a conversa da bancada inteira), um privado por agente e uma por terminal,
/// cada uma com o avatar, a hora e a última fala ou o estado. Abrir a de um
/// agente mostra só a conversa dele, e o composer manda para ele.
class ChatRooms extends StatelessWidget {
  const ChatRooms({
    required this.participants,
    required this.blocks,
    required this.room,
    required this.onOpen,
    this.showBench = true,
    this.showAgents = true,
    super.key,
  });

  /// As conversas privadas dos agentes; os terminais ficam sempre.
  final bool showAgents;

  /// A linha da conversa geral. Na coluna das bancadas ela não existe: a
  /// própria bancada é a conversa geral; sozinho, o chat precisa dela.
  final bool showBench;

  /// O avatar de cada conversa.
  static const avatar = 26.0;

  final List<ChatParticipantInfo> participants;

  /// A thread inteira: dela saem as prévias de cada conversa.
  final List<ChatBlock> blocks;

  /// A conversa aberta: `null` é a Geral.
  final String? room;
  final ValueChanged<String?> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final bench = lastPreview(benchBlocks(blocks, withPrivate: !showAgents));
    // Os agentes antes dos terminais: os terminais são a ponta da lista.
    final ordered = [
      if (showAgents)
        for (final p in participants)
          if (p.isAgent) p,
      for (final p in participants)
        if (!p.isAgent) p,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showBench)
          _RoomRow(
            key: const ValueKey('room-geral'),
            avatar: _IconAvatar(icon: EgIcons.message, color: c.textSecondary),
            title: 'Geral',
            line: _benchLine(context, bench),
            at: bench?.at,
            selected: room == null,
            onTap: () => onOpen(null),
          ),
        for (final (i, p) in ordered.indexed) ...[
          if (i > 0 || showBench) const SizedBox(height: EgeonSpace.s1),
          _ParticipantRow(
            participant: p,
            preview: lastPreview(roomBlocks(blocks, p.id)),
            selected: room == p.id,
            onTap: () => onOpen(p.id),
          ),
        ],
      ],
    );
  }

  /// "claude-2: texto" na Geral, que junta todos; "você: …" quando foi você.
  static Widget? _benchLine(BuildContext context, ChatPreview? preview) {
    final c = context.eg;
    if (preview == null) return null;
    return Text.rich(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: EgeonType.small.copyWith(
        color: c.textMuted,
        decoration: TextDecoration.none,
      ),
      TextSpan(
        children: [
          TextSpan(
            text:
                '${switch (preview.author) {
                  final id? => ChatPeople.nameOf(context, id),
                  null => 'você',
                }}: ',
            style: TextStyle(
              color: preview.author == null
                  ? c.textSecondary
                  : ChatPalette.ofId(context, preview.author!),
            ),
          ),
          TextSpan(text: preview.text),
        ],
      ),
    );
  }
}

/// O sinal, o texto e a cor do estado de um participante — os do card da
/// bancada; a coluna e o indicador no fim da conversa usam os mesmos. `null` é
/// parado.
(Widget, String, Color, FontWeight?)? activitySignal(
  EgeonColors c,
  ChatParticipantInfo participant,
) {
  String said(String fallback) =>
      participant.status.isEmpty ? fallback : participant.status;
  return switch (participant.activity) {
    'asking' => (
      const StatusDot(Status.attention, size: StatusDotSize.sm, animated: true),
      said('precisa de você'),
      c.attention,
      FontWeight.w500,
    ),
    'waiting' => (
      const StatusDot(Status.success, size: StatusDotSize.sm),
      'terminou',
      c.success,
      FontWeight.w500,
    ),
    'starting' => (
      const Spinner(size: 12),
      said('preparando…'),
      c.textMuted,
      null,
    ),
    'working' || 'retrying' => (
      const Spinner(size: 12),
      said('trabalhando…'),
      c.textPrimary,
      null,
    ),
    'background' || 'awaiting' => (
      const StatusDot(Status.background, size: StatusDotSize.sm),
      said('em segundo plano'),
      c.textPrimary,
      null,
    ),
    'failed' => (
      const StatusDot(Status.danger, size: StatusDotSize.sm),
      said('falhou'),
      c.danger,
      FontWeight.w500,
    ),
    'dead' => (
      const StatusDot(Status.dead, size: StatusDotSize.sm),
      said('terminal fechado'),
      c.textMuted,
      null,
    ),
    _ => null,
  };
}

/// A conversa de um participante: o avatar, o nome na cor e, embaixo, o estado
/// dele com os mesmos sinais do card da bancada — "precisa de você" em
/// laranja, "terminou" em verde, o giro de quem trabalha, a ampulheta do
/// segundo plano. Parado, a linha é a última fala, como numa conversa.
class _ParticipantRow extends StatelessWidget {
  const _ParticipantRow({
    required this.participant,
    required this.preview,
    required this.selected,
    required this.onTap,
  });

  final ChatParticipantInfo participant;
  final ChatPreview? preview;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = ChatWho(
      id: participant.id,
      address: participant.address,
      isAgent: participant.isAgent,
    );
    final color = participant.isAgent
        ? ChatPalette.of(context, who)
        : c.textPrimary;
    final state = activitySignal(c, participant);
    final Widget? line = switch (state) {
      (final glyph, final text, final tone, final weight) => Row(
        key: ValueKey('activity-${participant.activity}'),
        children: [
          SizedBox(width: 12, height: 12, child: Center(child: glyph)),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.small.copyWith(
                color: tone,
                fontWeight: weight,
                decoration: TextDecoration.none,
              ),
            ),
          ),
        ],
      ),
      null when preview != null => Text.rich(
        TextSpan(
          children: [
            if (preview!.author == null)
              TextSpan(
                text: 'você: ',
                style: TextStyle(color: c.textSecondary),
              ),
            TextSpan(text: preview!.text),
          ],
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: EgeonType.small.copyWith(
          color: c.textMuted,
          decoration: TextDecoration.none,
        ),
      ),
      null => null,
    };
    return _RoomRow(
      key: ValueKey('participant-${participant.id}'),
      avatar: participant.isAgent
          ? _InitialAvatar(name: participant.title, color: color)
          : _IconAvatar(icon: EgIcons.terminal, color: c.textSecondary),
      title: participant.title,
      titleColor: color,
      line: line,
      at: preview?.at,
      selected: selected,
      // Terminal fechado fica na lista, mas não recebe: sem mão e sem clique.
      onTap: participant.activity == 'dead' ? null : onTap,
    );
  }
}

/// Uma linha da lista (`.cv`): avatar de 26, título e hora em cima, a prévia
/// em uma linha embaixo; a aberta fica no `accentSoft`.
class _RoomRow extends StatelessWidget {
  const _RoomRow({
    required this.avatar,
    required this.title,
    required this.selected,
    required this.onTap,
    this.titleColor,
    this.line,
    this.at,
    super.key,
  });

  final Widget avatar;
  final String title;
  final Color? titleColor;

  /// A linha de baixo: a última fala ou o estado.
  final Widget? line;
  final DateTime? at;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onTap,
      semanticLabel: title,
      builder: (context, s) => DecoratedBox(
        decoration: BoxDecoration(
          color: selected
              ? c.accentSoft
              : s.hovered && onTap != null
              ? EgeonColors.overlay4
              : null,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: EgeonSpace.s3,
            vertical: 10,
          ),
          child: Row(
            children: [
              SizedBox(
                width: ChatRooms.avatar,
                height: ChatRooms.avatar,
                child: avatar,
              ),
              const SizedBox(width: EgeonSpace.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EgeonType.label.copyWith(
                              fontWeight: FontWeight.w600,
                              color: titleColor ?? c.textPrimary,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ),
                        if (at != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            _when(at!),
                            style: EgeonType.monoMeta.copyWith(
                              color: c.textDisabled,
                              decoration: TextDecoration.none,
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (line != null)
                      KeyedSubtree(
                        key: ValueKey('preview-$title'),
                        child: line!,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "14:02" hoje, "Ontem", e a data antes disso — como no mensageiro.
  static String _when(DateTime at) {
    final local = at.toLocal();
    final now = DateTime.now();
    final days = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(local.year, local.month, local.day)).inDays;
    String two(int n) => n.toString().padLeft(2, '0');
    if (days == 0) return '${two(local.hour)}:${two(local.minute)}';
    if (days == 1) return 'Ontem';
    return '${two(local.day)}/${two(local.month)}';
  }
}

/// O quadrado de raio 8 com a inicial na cor, sobre a cor a 14%.
class _InitialAvatar extends StatelessWidget {
  const _InitialAvatar({required this.name, required this.color});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    key: const ValueKey('chat-avatar'),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      // Redondo, como num mensageiro: o círculo diz "conversa".
      shape: BoxShape.circle,
    ),
    child: Center(
      child: Text(
        name.isEmpty ? '?' : name.characters.first.toUpperCase(),
        style: EgeonType.caption.copyWith(
          fontWeight: FontWeight.w600,
          color: color,
          decoration: TextDecoration.none,
        ),
      ),
    ),
  );
}

/// O quadrado da Geral e dos terminais, com o glifo no lugar da inicial.
class _IconAvatar extends StatelessWidget {
  const _IconAvatar({required this.icon, required this.color});

  final EgIconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      // Redondo, como num mensageiro: o círculo diz "conversa".
      shape: BoxShape.circle,
    ),
    child: Center(
      child: EgIcon(icon, size: EgIconSize.sm, color: color),
    ),
  );
}
