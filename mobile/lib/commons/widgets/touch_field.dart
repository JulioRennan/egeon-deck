import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoTextField;
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// O campo de texto do celular, com a cara do design system e a seleção, a lupa
/// e o colar do sistema. O `TextField` do DS é de mouse.
class TouchField extends StatelessWidget {
  const TouchField({
    required this.controller,
    required this.placeholder,
    this.focusNode,
    this.maxLines = 1,
    this.mono = false,
    this.plain = false,
    this.autofocus = false,
    this.action,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String placeholder;
  final FocusNode? focusNode;

  /// Acima de 1, o campo cresce até tantas linhas e o Enter quebra a linha.
  final int maxLines;

  /// Texto de máquina: sem correção, sem maiúscula automática.
  final bool mono;

  /// Sem moldura: quem o cerca a desenha.
  final bool plain;
  final bool autofocus;
  final TextInputAction? action;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    // 16 é o que se lê com o braço esticado.
    final style = (mono ? EgeonType.code : EgeonType.body).copyWith(
      fontSize: 16,
      height: 22 / 16,
      color: c.textPrimary,
    );
    return CupertinoTextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      placeholder: placeholder,
      placeholderStyle: style.copyWith(color: c.textSecondary),
      style: style,
      cursorColor: c.accent,
      keyboardAppearance: Brightness.dark,
      minLines: 1,
      maxLines: maxLines,
      autocorrect: !mono,
      enableSuggestions: !mono,
      smartDashesType: SmartDashesType.disabled,
      smartQuotesType: SmartQuotesType.disabled,
      textCapitalization: mono
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      textInputAction: action,
      onSubmitted: onSubmitted,
      padding: EdgeInsets.symmetric(
        horizontal: plain ? 4 : 12,
        vertical: plain ? 11 : 10,
      ),
      decoration: plain
          ? const BoxDecoration()
          : BoxDecoration(
              color: c.carbon,
              borderRadius: BorderRadius.circular(EgeonRadius.md),
              border: Border.all(color: c.lineStrong),
            ),
    );
  }
}
