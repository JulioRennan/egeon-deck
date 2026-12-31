import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../node/queue/domain/entities/queue_item.dart';
import '../cubit/chat_queue_cubit.dart';
import 'queue_bits.dart';

/// Os gestos sobre os itens da fila, para a faixa e o painel.
class QueueGestures {
  const QueueGestures({
    required this.onEdit,
    required this.onRaise,
    required this.onSendNow,
    required this.onRemove,
    required this.onPause,
  });

  /// Edita o item no composer; o número é a posição dele entre os próximos.
  final void Function(QueueItem item, int number) onEdit;
  final ValueChanged<String> onRaise;
  final ValueChanged<String> onSendNow;
  final ValueChanged<String> onRemove;
  final ValueChanged<bool> onPause;
}

/// A faixa logo acima do composer: "N na fila", "pausada" e o próximo com o
/// destino. O clique abre a lista — o que roda agora e cada item com editar,
/// subir, enviar agora e tirar — e o Pausar/Retomar. Sem nada na fila, some.
class QueueStrip extends StatefulWidget {
  const QueueStrip({
    required this.state,
    required this.gestures,
    this.editing,
    this.now,
    super.key,
  });

  final ChatQueueState state;
  final QueueGestures gestures;

  /// O item que está no composer, em destaque.
  final String? editing;

  /// O relógio do "rodando há"; nulo é o de agora.
  final DateTime? now;

  @override
  State<QueueStrip> createState() => _QueueStripState();
}

class _QueueStripState extends State<QueueStrip> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = widget.state;
    final next = state.next;
    final now = state.now;
    if (next.isEmpty && now == null) return const SizedBox.shrink();
    final first = next.firstOrNull;
    final muted = EgeonType.caption.copyWith(
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    final header = Row(
      children: [
        Expanded(
          child: Pressable(
            key: const ValueKey('queue-strip'),
            onPressed: () => setState(() => _open = !_open),
            semanticLabel:
                'Fila de prompts: ${next.length} itens. '
                '${_open ? 'Recolher' : 'Ver a fila'}',
            builder: (context, s) => SizedBox(
              height: 28,
              child: Row(
                spacing: 6,
                children: [
                  EgIcon(
                    EgIcons.queue,
                    size: EgIconSize.sm,
                    color: c.textSecondary,
                  ),
                  Text(
                    '${next.length} na fila',
                    style: EgeonType.caption.copyWith(
                      color: s.hovered ? c.textPrimary : c.textSecondary,
                      fontWeight: FontWeight.w600,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  if (state.paused)
                    Text(
                      'pausada',
                      key: const ValueKey('queue-strip-paused'),
                      style: muted.copyWith(color: c.attention),
                    ),
                  if (!_open && first != null) ...[
                    Text('·', style: muted),
                    Text('próximo', style: muted),
                    Flexible(
                      child: Text(
                        first.text,
                        key: const ValueKey('queue-strip-next'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted.copyWith(color: c.textPrimary),
                      ),
                    ),
                    Flexible(
                      child: QueueDestination(
                        id: state.queue.destination,
                        name: state.destination,
                      ),
                    ),
                  ],
                  Expanded(
                    child: _open
                        ? Text(
                            'cada item vai para o destino quando ele ficar '
                            'livre',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: muted,
                          )
                        : const SizedBox.shrink(),
                  ),
                  EgIcon(
                    _open ? EgIcons.chevronDown : EgIcons.chevronUp,
                    size: EgIconSize.xs,
                    color: c.textMuted,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open) ...[
          const SizedBox(width: 8),
          Button(
            key: const ValueKey('queue-strip-pause'),
            label: state.paused ? 'Retomar' : 'Pausar',
            icon: state.paused ? EgIcons.play : EgIcons.pause,
            size: ButtonSize.sm,
            kind: ButtonKind.ghost,
            selected: state.paused,
            onPressed: () => widget.gestures.onPause(!state.paused),
          ),
        ],
      ],
    );
    return Align(
      alignment: Alignment.bottomCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720 + 40),
        child: Container(
          margin: const EdgeInsets.only(bottom: EgeonSpace.s2),
          padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
          decoration: BoxDecoration(
            color: c.carbon,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
            border: Border.all(
              color: state.paused ? c.attentionSoft : c.lineSubtle,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              header,
              if (_open) ...[
                if (now != null) _nowRow(c, now),
                for (var i = 0; i < next.length; i++) _row(c, next[i], i + 1),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _nowRow(EgeonColors c, QueueItem item) {
    final at = item.sentAt;
    final style = EgeonType.caption.copyWith(
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    return Padding(
      key: const ValueKey('queue-strip-now'),
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        spacing: 8,
        children: [
          EgIcon(EgIcons.play, size: EgIconSize.xs, color: c.running),
          Expanded(
            child: Text(
              item.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(color: c.textPrimary),
            ),
          ),
          Text(
            '${widget.state.nameOf(item.sentTo)} rodando'
            '${at == null ? '' : ' há ${sinceLabel(at, widget.now ?? DateTime.now())}'}',
            style: style,
          ),
        ],
      ),
    );
  }

  Widget _row(EgeonColors c, QueueItem item, int number) {
    final g = widget.gestures;
    final editing = item.id == widget.editing;
    return Container(
      key: ValueKey('queue-strip-item-${item.id}'),
      padding: const EdgeInsets.only(left: 4),
      decoration: BoxDecoration(
        color: editing ? c.accentSoft : null,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: Row(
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
            child: Text(
              item.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.caption.copyWith(
                color: c.textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          Flexible(
            child: QueueDestination(
              id: widget.state.queue.destination,
              name: widget.state.destination,
            ),
          ),
          QueueAction(
            key: ValueKey('queue-edit-${item.id}'),
            icon: EgIcons.edit,
            tooltip: 'Editar item',
            onPressed: () => g.onEdit(item, number),
          ),
          QueueAction(
            key: ValueKey('queue-raise-${item.id}'),
            icon: EgIcons.chevronUp,
            tooltip: 'Subir na fila',
            onPressed: number > 1 ? () => g.onRaise(item.id) : null,
          ),
          QueueAction(
            key: ValueKey('queue-send-${item.id}'),
            icon: EgIcons.send,
            tooltip: 'Enviar agora',
            onPressed: () => g.onSendNow(item.id),
          ),
          QueueAction(
            key: ValueKey('queue-remove-${item.id}'),
            icon: EgIcons.x,
            tooltip: 'Tirar da fila',
            onPressed: () => g.onRemove(item.id),
          ),
        ],
      ),
    );
  }
}
