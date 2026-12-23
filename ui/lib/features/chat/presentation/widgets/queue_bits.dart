import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import 'chat_palette.dart';

/// Há quanto tempo, curto: "40 s", "12 min", "2 h".
String sinceLabel(DateTime at, DateTime now) {
  final elapsed = now.difference(at);
  if (elapsed.inMinutes < 1) return '${elapsed.inSeconds.clamp(0, 59)} s';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes} min';
  return '${elapsed.inHours} h';
}

/// "→ destino", com o nome na cor do agente.
class QueueDestination extends StatelessWidget {
  const QueueDestination({required this.id, required this.name, super.key});

  /// O nó, que dá a cor; nulo é ninguém ligado.
  final String? id;
  final String name;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.caption.copyWith(
      color: c.textMuted,
      decoration: TextDecoration.none,
    );
    return Text.rich(
      TextSpan(
        text: '→ ',
        children: [
          TextSpan(
            text: name,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: id == null ? c.textMuted : ChatPalette.ofId(context, id!),
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// Uma ação de um item da fila: o botão de ícone compacto do DS.
class QueueAction extends StatelessWidget {
  const QueueAction({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final EgIconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => eg.IconButton(
    icon: icon,
    tooltip: tooltip,
    compact: true,
    onPressed: onPressed,
  );
}

/// O rótulo de uma seção do painel: "Agora", "Próximos 3".
class QueueSectionLabel extends StatelessWidget {
  const QueueSectionLabel(this.text, {this.count, super.key});

  final String text;
  final int? count;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
      child: Row(
        children: [
          Text(
            text,
            style: EgeonType.caption.copyWith(
              color: c.textMuted,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.none,
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Text(
              '$count',
              style: EgeonType.monoMeta.copyWith(
                color: c.textMuted,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
