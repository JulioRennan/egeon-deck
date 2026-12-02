import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import 'chat_palette.dart';
import 'message_frame.dart';

/// A lista de conversas da bancada, como num mensageiro: no topo a Geral (a
/// conversa da bancada inteira), depois uma por agente e uma por terminal, cada
/// uma com o avatar, a última fala e a hora. Abrir a de um agente mostra só a
/// conversa dele, e o composer manda para ele.
class ParticipantsColumn extends StatelessWidget {
  const ParticipantsColumn({
    required this.participants,
    required this.blocks,
    required this.room,
    required this.onOpen,
    this.width = maxWidth,
    super.key,
  });

  static const maxWidth = 320.0;
  static const minWidth = 232.0;

  /// O avatar de cada conversa, e o do cacho da Geral.
  static const avatar = 44.0;

  /// A largura da lista: 320 quando cabe, até 232 quando a janela aperta —
  /// a conversa ao lado tem de continuar legível.
  static double widthFor(double available) =>
      (available * 0.32).clamp(minWidth, maxWidth);

  final double width;

  final List<ChatParticipantInfo> participants;

  /// A thread inteira: dela saem as prévias de cada conversa.
  final List<ChatBlock> blocks;

  /// A conversa aberta: `null` é a Geral.
  final String? room;
  final ValueChanged<String?> onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agents = [
      for (final p in participants)
        if (p.isAgent) p,
    ];
    final shells = [
      for (final p in participants)
        if (!p.isAgent) p,
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: c.lineSubtle)),
      ),
      child: SizedBox(
        width: width,
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          children: [
            _ChatRow(
              key: const ValueKey('room-geral'),
              avatar: _BenchAvatar(agents: agents),
              title: 'Geral',
              line: _benchLine(c, lastPreview(benchBlocks(blocks))),
              at: lastPreview(benchBlocks(blocks))?.at,
              selected: room == null,
              onTap: () => onOpen(null),
            ),
            for (final (title, group) in [
              ('Agentes', agents),
              ('Terminais', shells),
            ])
              if (group.isNotEmpty) ...[
                _SectionTitle(title),
                for (final p in group)
                  _ParticipantRow(
                    participant: p,
                    preview: lastPreview(roomBlocks(blocks, p.id)),
                    selected: room == p.id,
                    onTap: () => onOpen(p.id),
                  ),
              ],
          ],
        ),
      ),
    );
  }

  /// "claude-2: texto" na Geral, que junta todos; "você: …" quando foi você.
  static Widget? _benchLine(EgeonColors c, ChatPreview? preview) {
    if (preview == null) return null;
    return Text.rich(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: EgeonType.small.copyWith(
        color: c.textSecondary,
        decoration: TextDecoration.none,
      ),
      TextSpan(
        children: [
          TextSpan(
            text: '${preview.author ?? 'você'}: ',
            style: TextStyle(
              color: preview.author == null
                  ? c.textSecondary
                  : ChatPalette.ofId(c, preview.author!),
            ),
          ),
          TextSpan(text: preview.text),
        ],
      ),
    );
  }
}

/// O título de uma seção da lista: separa a Geral dos agentes e os agentes
/// dos terminais, que juntos se confundiam.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 22, 14, 8),
    child: Text(
      text,
      key: ValueKey('section-$text'),
      style: EgeonType.caption.copyWith(
        color: context.eg.textSecondary,
        fontWeight: FontWeight.w600,
        decoration: TextDecoration.none,
      ),
    ),
  );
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

  /// O sinal, o texto e a cor do estado — os do card da bancada. `null` é
  /// parado: a linha fica com a última fala.
  (Widget, String, Color, FontWeight?)? _state(EgeonColors c) {
    String said(String fallback) =>
        participant.status.isEmpty ? fallback : participant.status;
    return switch (participant.activity) {
      'asking' => (
        const StatusDot(
          Status.attention,
          size: StatusDotSize.sm,
          animated: true,
        ),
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

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final who = ChatWho(
      id: participant.id,
      address: participant.address,
      isAgent: participant.isAgent,
    );
    final color = participant.isAgent ? ChatPalette.of(c, who) : c.textPrimary;
    final state = _state(c);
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
          color: c.textSecondary,
          decoration: TextDecoration.none,
        ),
      ),
      null => null,
    };
    return _ChatRow(
      key: ValueKey('participant-${participant.id}'),
      avatar: participant.isAgent
          ? ChatAvatar(
              name: participant.id,
              color: color,
              size: ParticipantsColumn.avatar,
            )
          : _ShellAvatar(color: c.textSecondary),
      title: participant.id,
      titleColor: color,
      line: line,
      at: preview?.at,
      selected: selected,
      // Terminal fechado fica na lista, mas não recebe: sem mão e sem clique.
      onTap: participant.activity == 'dead' ? null : onTap,
    );
  }
}

/// Uma linha da lista: avatar de 44, título e hora em cima, a prévia em uma
/// linha embaixo, com o respiro do mensageiro; a aberta fica no `steel`.
class _ChatRow extends StatelessWidget {
  const _ChatRow({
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Pressable(
        onPressed: onTap,
        semanticLabel: title,
        builder: (context, s) => DecoratedBox(
          decoration: BoxDecoration(
            color: selected
                ? c.steel
                : s.hovered && onTap != null
                ? EgeonColors.overlay4
                : null,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                SizedBox(
                  width: ParticipantsColumn.avatar,
                  height: ParticipantsColumn.avatar,
                  child: avatar,
                ),
                const SizedBox(width: 14),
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
                          if (at != null)
                            Text(
                              _when(at!),
                              style: EgeonType.caption.copyWith(
                                color: c.textSecondary,
                                decoration: TextDecoration.none,
                              ),
                            ),
                        ],
                      ),
                      if (line != null) ...[
                        const SizedBox(height: 3),
                        KeyedSubtree(
                          key: ValueKey('preview-$title'),
                          child: line!,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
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

/// O avatar da Geral: um cacho de até três agentes, dois em cima e um
/// embaixo, cada um com o anel do fundo; com mais gente, o "+x" no canto de
/// baixo à direita, só texto. Cabe no quadrado dos outros avatares: os nomes
/// da lista ficam alinhados.
class _BenchAvatar extends StatelessWidget {
  const _BenchAvatar({required this.agents});

  final List<ChatParticipantInfo> agents;

  static const _size = 22.0;
  static const _spots = [Offset(0, 0), Offset(19, 0), Offset(9.5, 18)];

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (agents.isEmpty) {
      return ChatAvatar(
        name: '#',
        color: c.textSecondary,
        size: ParticipantsColumn.avatar,
      );
    }
    final shown = agents.take(_spots.length).toList();
    final rest = agents.length - shown.length;
    return Stack(
      key: const ValueKey('bench-avatar'),
      clipBehavior: Clip.none,
      children: [
        for (final (i, p) in shown.indexed)
          Positioned(
            left: _spots[i].dx - 2,
            top: _spots[i].dy - 2,
            child: _Badge(
              child: ChatAvatar(
                name: p.id,
                color: ChatPalette.of(
                  c,
                  ChatWho(id: p.id, address: p.address, isAgent: true),
                ),
                size: _size,
              ),
            ),
          ),
        if (rest > 0)
          Positioned(
            right: -2,
            bottom: -1,
            child: Text(
              '+$rest',
              key: const ValueKey('bench-more'),
              style: EgeonType.caption.copyWith(
                color: c.textSecondary,
                fontWeight: FontWeight.w600,
                decoration: TextDecoration.none,
              ),
            ),
          ),
      ],
    );
  }
}

/// O círculo do terminal, com o glifo dele no lugar da inicial.
class _ShellAvatar extends StatelessWidget {
  const _ShellAvatar({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: ParticipantsColumn.avatar,
    height: ParticipantsColumn.avatar,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: 0.16),
    ),
    child: EgIcon(EgIcons.terminal, size: 18, color: color),
  );
}

/// O anel do fundo da coluna em volta do que fica no canto do avatar: separa
/// os dois círculos, como no mensageiro.
class _Badge extends StatelessWidget {
  const _Badge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: context.eg.obsidian,
    ),
    child: Padding(padding: const EdgeInsets.all(2), child: child),
  );
}
