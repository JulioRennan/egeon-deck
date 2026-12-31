import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/kbd.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import 'queue_bits.dart';

/// A barra acima do campo enquanto um item da fila está no composer:
/// "Editando item N · → destino · ↵ salva · esc cancela · Cancelar".
class QueueEditBar extends StatelessWidget {
  const QueueEditBar({
    required this.number,
    required this.destinationId,
    required this.destination,
    required this.onCancel,
    super.key,
  });

  /// A posição do item entre os próximos; nula é um pedido feito sendo
  /// ajustado para ir de novo.
  final int? number;
  final String? destinationId;
  final String destination;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final muted = EgeonType.caption.copyWith(
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    return Row(
      key: const ValueKey('queue-edit-bar'),
      spacing: 8,
      children: [
        EgIcon(EgIcons.edit, size: EgIconSize.sm, color: c.accent),
        Flexible(
          child: Text(
            number == null
                ? 'Mandando de novo · entra como o próximo da fila'
                : 'Editando item $number',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.caption.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
        ),
        Flexible(
          child: QueueDestination(id: destinationId, name: destination),
        ),
        const Spacer(),
        const Kbd('↵'),
        Text('salva ·', style: muted),
        const Kbd('esc'),
        Text('cancela', style: muted),
        Button(
          key: const ValueKey('queue-edit-cancel'),
          label: 'Cancelar',
          size: ButtonSize.sm,
          kind: ButtonKind.ghost,
          onPressed: onCancel,
        ),
      ],
    );
  }
}
