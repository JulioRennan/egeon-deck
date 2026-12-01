import 'package:flutter/widgets.dart';

/// Texto em fonte mono em que só o caractere que mudou rola para cima, como
/// um contador. O resto fica parado, e o texto não pula de largura.
class RollingText extends StatelessWidget {
  const RollingText(this.text, {required this.style, super.key});

  final String text;
  final TextStyle style;

  static const duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final chars = text.characters.toList();
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Indexado pela direita: num contador que cresce (59:59 → 1:00:00) os
        // dígitos das unidades continuam no mesmo lugar e só o novo entra.
        for (var i = 0; i < chars.length; i++)
          ClipRect(
            child: AnimatedSwitcher(
              key: ValueKey(chars.length - i),
              duration: duration,
              transitionBuilder: (child, animation) => _roll(
                child,
                animation,
                entering: child.key == ValueKey(chars[i]),
              ),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.center,
                children: [...previous, ?current],
              ),
              child: Text(
                chars[i],
                key: ValueKey(chars[i]),
                maxLines: 1,
                style: style,
              ),
            ),
          ),
      ],
    );
  }

  /// O que entra sobe de baixo. O que sai roda a mesma animação ao
  /// contrário, de 1 a 0, e por isso começa onde está e some por cima.
  static Widget _roll(
    Widget child,
    Animation<double> animation, {
    required bool entering,
  }) {
    final offset = Tween<Offset>(
      begin: Offset(0, entering ? 0.9 : -0.9),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOut));
    return SlideTransition(
      position: offset,
      child: FadeTransition(opacity: animation, child: child),
    );
  }
}
