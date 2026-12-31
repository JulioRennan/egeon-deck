import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../node/queue/domain/entities/queue_item.dart';
import '../cubit/chat_queue_cubit.dart';
import 'queue_bits.dart';
import 'queue_strip.dart';

/// O painel da fila à direita da conversa: Agora, Próximos (subir, tirar e
/// "editando no composer…") e Feitos, recolhível (ver a resposta, mandar de
/// novo, ajustar e mandar de novo), com Pausar/Retomar e fechar.
class ChatQueuePanel extends StatefulWidget {
  const ChatQueuePanel({
    required this.state,
    required this.gestures,
    required this.onClose,
    required this.onView,
    required this.onResend,
    required this.onEditResend,
    this.editing,
    this.now,
    super.key,
  });

  static const width = 340.0;

  final ChatQueueState state;
  final QueueGestures gestures;
  final VoidCallback onClose;

  /// Abre a conversa de quem respondeu ao item feito.
  final ValueChanged<String> onView;
  final ValueChanged<String> onResend;
  final ValueChanged<String> onEditResend;
  final String? editing;
  final DateTime? now;

  @override
  State<ChatQueuePanel> createState() => _ChatQueuePanelState();
}

class _ChatQueuePanelState extends State<ChatQueuePanel> {
  var _doneOpen = true;

  TextStyle _caption(EgeonColors c) =>
      EgeonType.caption.copyWith(decoration: TextDecoration.none);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = widget.state;
    final next = state.next;
    final now = state.now;
    final done = state.done;
    return DecoratedBox(
      key: const ValueKey('chat-queue-panel'),
      decoration: BoxDecoration(
        color: c.graphite,
        border: Border(left: BorderSide(color: c.lineSubtle)),
      ),
      child: SizedBox(
        width: ChatQueuePanel.width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      Flexible(
                        child: Text(
                          'Fila de prompts',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: EgeonType.label.copyWith(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w600,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                      Text(
                        '${next.length}',
                        style: EgeonType.monoMeta.copyWith(
                          color: c.textMuted,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const Spacer(),
                      if (state is ChatQueueShown)
                        Button(
                          key: const ValueKey('queue-panel-pause'),
                          label: state.paused ? 'Retomar' : 'Pausar',
                          icon: state.paused ? EgIcons.play : EgIcons.pause,
                          size: ButtonSize.sm,
                          kind: ButtonKind.ghost,
                          selected: state.paused,
                          onPressed: () =>
                              widget.gestures.onPause(!state.paused),
                        ),
                      eg.IconButton(
                        key: const ValueKey('queue-panel-close'),
                        icon: EgIcons.x,
                        tooltip: 'Fechar a fila',
                        compact: true,
                        onPressed: widget.onClose,
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    switch (state) {
                      ChatQueueAbsent() =>
                        'A bancada ainda não tem fila: mande algo em Fila '
                            'pelo composer e ela nasce.',
                      _ when state.paused =>
                        'Pausada. Nada novo é enviado até você retomar.',
                      _ =>
                        'Cada item vai para ${state.destination} assim que '
                            'ficar livre.',
                    },
                    style: _caption(
                      c,
                    ).copyWith(color: state.paused ? c.attention : c.textMuted),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                children: [
                  if (now != null) ...[
                    const QueueSectionLabel('Agora'),
                    _nowCard(c, now),
                  ],
                  QueueSectionLabel('Próximos', count: next.length),
                  if (next.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Text(
                        'Nada na fila.',
                        style: _caption(c).copyWith(color: c.textMuted),
                      ),
                    ),
                  for (var i = 0; i < next.length; i++)
                    _nextRow(c, next[i], i + 1),
                  if (done.isNotEmpty) ...[
                    Pressable(
                      key: const ValueKey('queue-done-toggle'),
                      onPressed: () => setState(() => _doneOpen = !_doneOpen),
                      semanticLabel: 'Feitos',
                      builder: (context, s) => Row(
                        children: [
                          QueueSectionLabel('Feitos', count: done.length),
                          EgIcon(
                            _doneOpen
                                ? EgIcons.chevronDown
                                : EgIcons.chevronRight,
                            size: EgIconSize.xs,
                            color: c.textMuted,
                          ),
                        ],
                      ),
                    ),
                    if (_doneOpen)
                      for (final item in done.reversed) _doneRow(c, item),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _nowCard(EgeonColors c, QueueItem item) {
    final at = item.sentAt;
    return Container(
      key: const ValueKey('queue-panel-now'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: c.runningSoft,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 6,
            children: [
              EgIcon(EgIcons.play, size: EgIconSize.xs, color: c.running),
              Flexible(
                child: QueueDestination(
                  id: item.sentTo,
                  name: widget.state.nameOf(item.sentTo),
                ),
              ),
              if (at != null)
                Text(
                  'rodando há ${sinceLabel(at, widget.now ?? DateTime.now())}',
                  style: _caption(c).copyWith(color: c.textMuted),
                ),
            ],
          ),
          Text(
            item.text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: _caption(c).copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }

  Widget _nextRow(EgeonColors c, QueueItem item, int number) {
    final g = widget.gestures;
    final editing = item.id == widget.editing;
    return Container(
      key: ValueKey('queue-panel-item-${item.id}'),
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
      decoration: BoxDecoration(
        color: editing ? c.accentSoft : c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: editing ? Border.all(color: c.accent) : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          SizedBox(
            width: 16,
            child: Text(
              '$number',
              style: EgeonType.monoMeta.copyWith(
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          Expanded(
            child: Pressable(
              onPressed: () => g.onEdit(item, number),
              semanticLabel: 'Editar item $number',
              builder: (context, s) => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    item.text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: _caption(c).copyWith(color: c.textPrimary),
                  ),
                  if (editing)
                    Text(
                      'editando no composer…',
                      style: _caption(c).copyWith(color: c.accent),
                    ),
                  QueueDestination(
                    id: widget.state.queue.destination,
                    name: widget.state.destination,
                  ),
                ],
              ),
            ),
          ),
          QueueAction(
            key: ValueKey('queue-panel-raise-${item.id}'),
            icon: EgIcons.chevronUp,
            tooltip: 'Subir na fila',
            onPressed: number > 1 ? () => g.onRaise(item.id) : null,
          ),
          QueueAction(
            key: ValueKey('queue-panel-remove-${item.id}'),
            icon: EgIcons.x,
            tooltip: 'Tirar da fila',
            onPressed: () => g.onRemove(item.id),
          ),
        ],
      ),
    );
  }

  Widget _doneRow(EgeonColors c, QueueItem item) {
    final at = item.sentAt;
    final to = item.sentTo;
    return Padding(
      key: ValueKey('queue-panel-done-${item.id}'),
      padding: const EdgeInsets.fromLTRB(8, 4, 4, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: EgIcon(EgIcons.check, size: EgIconSize.xs, color: c.success),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  item.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _caption(c).copyWith(color: c.textSecondary),
                ),
                Row(
                  spacing: 4,
                  children: [
                    Flexible(
                      child: QueueDestination(
                        id: to,
                        name: widget.state.nameOf(to),
                      ),
                    ),
                    if (at != null)
                      Text(
                        '· há ${sinceLabel(at, widget.now ?? DateTime.now())}',
                        style: _caption(c).copyWith(color: c.textMuted),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (to != null)
            QueueAction(
              key: ValueKey('queue-view-${item.id}'),
              icon: EgIcons.message,
              tooltip: 'Ver a resposta na conversa',
              onPressed: () => widget.onView(to),
            ),
          QueueAction(
            key: ValueKey('queue-resend-${item.id}'),
            icon: EgIcons.refresh,
            tooltip: 'Mandar de novo, como está',
            onPressed: () => widget.onResend(item.text),
          ),
          QueueAction(
            key: ValueKey('queue-edit-resend-${item.id}'),
            icon: EgIcons.edit,
            tooltip: 'Ajustar e mandar de novo',
            onPressed: () => widget.onEditResend(item.text),
          ),
        ],
      ),
    );
  }
}
