import 'package:flutter/widgets.dart';

import '../../../theme/egeon_tokens.dart';
import 'motion.dart';

/// Um texto que, ao mudar, aparece sendo escrito, com o cursor na ponta. O da
/// montagem entra pronto: só a troca se escreve.
///
/// Dê a ele a chave do dono do texto (o id da bancada): sem ela, trocar de dono
/// no mesmo lugar pareceria uma troca de nome.
class TypedText extends StatefulWidget {
  const TypedText(
    this.text, {
    required this.style,
    this.typing = true,
    this.maxLines = 1,
    super.key,
  });

  final String text;
  final TextStyle style;

  /// `false` troca direto.
  final bool typing;
  final int maxLines;

  static const cursor = '▏';

  @override
  State<TypedText> createState() => _TypedTextState();
}

class _TypedTextState extends State<TypedText>
    with SingleTickerProviderStateMixin {
  late final _typing = AnimationController(vsync: this, value: 1);

  @override
  void didUpdateWidget(TypedText old) {
    super.didUpdateWidget(old);
    if (!widget.typing) {
      _typing.value = 1;
    } else if (widget.text != old.text) {
      _typing
        ..duration = egDuration(
          context,
          EgeonMotion.typedLetter * widget.text.characters.length,
        )
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _typing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _typing,
    builder: (context, _) {
      final letters = widget.text.characters;
      return Text(
        _typing.value == 1
            ? widget.text
            : '${letters.take((letters.length * _typing.value).floor())}'
                  '${TypedText.cursor}',
        semanticsLabel: widget.text,
        maxLines: widget.maxLines,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      );
    },
  );
}
