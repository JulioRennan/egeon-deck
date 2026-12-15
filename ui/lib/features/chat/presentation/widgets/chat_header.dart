import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_participant.dart';
import 'chat_palette.dart';
import 'message_frame.dart';

/// O topo da conversa (56): na Geral, "Geral" e quem está nela; no privado, o
/// avatar, o nome na cor do agente e embaixo `bancada/agente · estado`. À
/// direita a Fila N, as Skills (quem as monta é a home), o papel e regras (só
/// no privado) e abrir no canvas.
class ChatHeader extends StatelessWidget {
  const ChatHeader({
    required this.participants,
    required this.queueCount,
    required this.queueOpen,
    required this.onToggleQueue,
    this.room,
    this.onEditAgent,
    this.onShowCanvas,
    this.skills,
    this.files,
    super.key,
  });

  static const height = 56.0;

  /// "Arquivos ao lado" (decisão 94): quem compõe a tela o monta.
  final Widget? files;

  /// O botão Skills: do agente no privado, da bancada na Geral.
  final Widget? skills;

  final List<ChatParticipantInfo> participants;

  /// A conversa privada aberta; nulo é a Geral.
  final ChatParticipantInfo? room;
  final int queueCount;
  final bool queueOpen;
  final VoidCallback onToggleQueue;

  /// Abre o formulário do agente (papel e regras), o mesmo do card.
  final ValueChanged<String>? onEditAgent;
  final VoidCallback? onShowCanvas;

  /// "claude, revisor e você": quem lê a Geral.
  String get _members {
    final names = [
      for (final p in participants)
        if (!p.isDead) p.id,
    ];
    return names.isEmpty ? 'só você' : '${names.join(', ')} e você';
  }

  /// O estado em palavras: a linha que o core manda ou, sem ela, o que o
  /// participante faz.
  static String stateOf(ChatParticipantInfo p) {
    if (p.status.isNotEmpty) return p.status;
    if (p.needsAttention) return 'esperando você';
    if (p.isWorking) return 'em trabalho';
    return switch (p.activity) {
      'done' => 'terminou',
      'dead' => 'fechado',
      _ => 'parado',
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final room = this.room;
    final muted = EgeonType.caption.copyWith(
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    final title = EgeonType.label.copyWith(
      fontSize: 15,
      height: 20 / 15,
      fontWeight: FontWeight.w600,
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    final color = room == null || !room.isAgent
        ? c.textPrimary
        : ChatPalette.ofId(c, room.id);
    return Container(
      key: const ValueKey('chat-header'),
      height: height,
      padding: const EdgeInsets.fromLTRB(24, 0, 16, 0),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: 12,
        children: [
          if (room != null) ChatAvatar(name: room.id, color: color, size: 32),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  room?.id ?? 'Geral',
                  key: const ValueKey('chat-header-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: title.copyWith(color: color),
                ),
                Text(
                  room == null
                      ? _members
                      : '${room.address} · ${stateOf(room)}',
                  key: const ValueKey('chat-header-sub'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: room == null
                      ? muted
                      : EgeonType.monoMeta.copyWith(
                          color: c.textMuted,
                          decoration: TextDecoration.none,
                        ),
                ),
              ],
            ),
          ),
          Button(
            key: const ValueKey('chat-queue-toggle'),
            label: 'Fila $queueCount',
            icon: EgIcons.queue,
            size: ButtonSize.sm,
            kind: ButtonKind.ghost,
            selected: queueOpen,
            onPressed: onToggleQueue,
          ),
          ?skills,
          if (room != null && room.isAgent && onEditAgent != null)
            eg.IconButton(
              key: const ValueKey('chat-edit-agent'),
              icon: EgIcons.edit,
              tooltip: 'Papel e regras do agente',
              onPressed: () => onEditAgent!(room.id),
            ),
          ?files,
          if (onShowCanvas != null)
            eg.IconButton(
              key: const ValueKey('chat-show-canvas'),
              icon: EgIcons.canvas,
              tooltip: room == null
                  ? 'Ver a bancada no canvas'
                  : 'Ver ${room.id} no canvas',
              onPressed: onShowCanvas,
            ),
        ],
      ),
    );
  }
}
