import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_tokens.dart';
import '../../../theme/egeon_type.dart';
import '../eg/button.dart';
import '../eg/eg_icon.dart';

/// A prévia web onde ainda não há página nativa (Windows, Linux): diz isso e
/// leva ao navegador. [url] nula espera o endereço (o `.html` servido pelo
/// core); [label] é o que se mostra dele, e [failure], a recusa de quem
/// serve.
class WebUnavailable extends StatelessWidget {
  const WebUnavailable({
    required this.label,
    this.url,
    this.failure,
    this.onOpenExternal,
    super.key,
  });

  final String label;
  final String? url;
  final String? failure;

  /// "Abrir no navegador", com a [url].
  final ValueChanged<String>? onOpenExternal;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final url = this.url;
    final open = onOpenExternal;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s3,
        children: [
          EgIcon(EgIcons.globe, size: EgIconSize.lg, color: c.textMuted),
          Text(
            'A prévia web ainda é só do macOS',
            style: EgeonType.small.copyWith(color: c.textPrimary),
          ),
          Text(
            label,
            style: EgeonType.monoMeta.copyWith(color: c.textSecondary),
          ),
          if (failure case final failure?)
            Text(failure, style: EgeonType.small.copyWith(color: c.danger)),
          Button(
            key: const ValueKey('web-open-browser'),
            label: 'Abrir no navegador',
            size: ButtonSize.sm,
            onPressed: url == null || open == null ? null : () => open(url),
          ),
        ],
      ),
    );
  }
}
