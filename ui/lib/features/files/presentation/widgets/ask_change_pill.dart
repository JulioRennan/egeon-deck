import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../theme/egeon_tokens.dart';

/// A pastilha de vidro da seleção no editor: abre a caixa do pedido. A caixa
/// não abre sozinha porque levaria o teclado de quem só quer copiar ou digitar
/// por cima.
class AskChangePill extends StatelessWidget {
  const AskChangePill({required this.onPressed, super.key});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => GlassSurface(
    radius: EgeonRadius.lg,
    padding: const EdgeInsets.all(EgeonSpace.s1),
    child: Button(
      key: const ValueKey('ask-change'),
      label: 'Pedir mudança',
      kind: ButtonKind.ghost,
      size: ButtonSize.sm,
      onPressed: onPressed,
    ),
  );
}
