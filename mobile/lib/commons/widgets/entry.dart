import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoTextField;
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/services.dart' show TextCapitalization;
import 'package:flutter/widgets.dart';

import '../touch_type.dart';

/// Um campo com moldura: a busca, o nome, o papel de um agente.
class Entry extends StatelessWidget {
  const Entry({
    required this.controller,
    required this.placeholder,
    this.icon,
    this.lines = 1,
    this.autofocus = false,
    this.color,
    this.capitalize = false,
    this.onChanged,
    this.onSubmitted,
    super.key,
  });

  final TextEditingController controller;
  final String placeholder;
  final EgIconData? icon;

  /// Acima de 1, começa em duas linhas e cresce até tantas.
  final int lines;
  final bool autofocus;

  /// A cor do que se escreve: o nome já na cor de quem o terá.
  final Color? color;
  final bool capitalize;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final long = lines > 1;
    final style = TouchType.input.copyWith(
      color: color ?? c.textPrimary,
      fontWeight: color == null ? null : FontWeight.w600,
    );
    return CupertinoTextField(
      controller: controller,
      autofocus: autofocus,
      placeholder: placeholder,
      placeholderStyle: style.copyWith(
        color: c.textSecondary,
        fontWeight: FontWeight.w400,
      ),
      style: style,
      cursorColor: c.accent,
      keyboardAppearance: Brightness.dark,
      minLines: long ? 2 : 1,
      maxLines: lines,
      textCapitalization: capitalize
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      prefix: icon == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 12),
              child: EgIcon(icon!, size: 18, color: c.textSecondary),
            ),
      padding: EdgeInsets.fromLTRB(icon == null ? 12 : 10, 10, 12, 10),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.md),
        border: Border.all(color: c.lineStrong),
      ),
    );
  }
}

/// O rótulo em cima de um campo, com uma explicação se precisar.
class Labeled extends StatelessWidget {
  const Labeled({
    required this.label,
    required this.child,
    this.hint,
    super.key,
  });

  final String label;
  final String? hint;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: TouchType.label),
      if (hint case final hint?)
        Text(
          hint,
          style: TouchType.small.copyWith(
            height: 20 / 13,
            color: context.eg.textSecondary,
          ),
        ),
      const SizedBox(height: 6),
      child,
    ],
  );
}
