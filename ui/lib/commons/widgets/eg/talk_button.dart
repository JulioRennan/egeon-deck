import 'package:flutter/widgets.dart';

import 'eg_icon.dart';
import 'round_button.dart';

/// O botão que abre a conversa por voz, no lugar do enviar enquanto o campo está
/// vazio. Um só para o chat e o Duo: quem muda um muda o outro.
class TalkButton extends StatelessWidget {
  const TalkButton({required this.onPressed, super.key});

  final VoidCallback onPressed;

  /// A altura do enviar do chat, cujo lugar ele toma.
  static const size = 34.0;

  @override
  Widget build(BuildContext context) => RoundButton(
    icon: EgIcons.wave,
    tooltip: 'Conversar por voz',
    filled: true,
    size: size,
    onPressed: onPressed,
  );
}
