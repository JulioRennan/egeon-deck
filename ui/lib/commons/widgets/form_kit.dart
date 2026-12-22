import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_type.dart';
import 'eg/checkbox.dart';
import 'eg/radio.dart';
import 'eg/text_area.dart';
import 'eg/text_field.dart';

/// O rótulo de uma seção de formulário ("Branch da bancada", "Template"):
/// `caption` em `textSecondary`, acima do que descreve.
class FormLabel extends StatelessWidget {
  const FormLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(
        color: context.eg.textSecondary,
        fontWeight: FontWeight.w500,
        decoration: TextDecoration.none,
      ),
    ),
  );
}

/// Campo de texto de formulário: uma linha (`TextField` do DS) ou, com
/// [maxLines] maior, várias (`TextArea`).
class FormTextField extends StatelessWidget {
  const FormTextField({
    required this.controller,
    this.placeholder,
    this.autofocus = false,
    this.maxLines = 1,
    this.minLines,
    this.onKeyEvent,
    this.onSubmitted,
    this.onChanged,
    this.focusNode,
    super.key,
  });

  final TextEditingController controller;
  final String? placeholder;
  final bool autofocus;
  final int maxLines;

  /// Linhas mínimas do campo de várias linhas.
  final int? minLines;

  /// Tecla antes do campo: devolver `handled` come o evento (o Enter que manda
  /// em vez de quebrar a linha).
  final KeyEventResult Function(KeyEvent event)? onKeyEvent;
  final VoidCallback? onSubmitted;
  final ValueChanged<String>? onChanged;

  /// De fora, para quem compõe pôr o teclado no campo depois de um gesto.
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final field = maxLines > 1
        ? TextArea(
            controller: controller,
            placeholder: placeholder,
            autofocus: autofocus,
            focusNode: focusNode,
            rows: minLines ?? maxLines,
            onChanged: onChanged,
          )
        : TextField(
            controller: controller,
            placeholder: placeholder,
            autofocus: autofocus,
            focusNode: focusNode,
            onChanged: onChanged,
            onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
          );
    if (onKeyEvent == null) return field;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: (_, event) => onKeyEvent!(event),
      child: field,
    );
  }
}

/// Uma opção de um grupo: só uma marcada por vez (`Radio` do DS).
class FormRadio extends StatelessWidget {
  const FormRadio({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) =>
      Radio(checked: selected, onSelected: onTap, label: Text(label));
}

/// Uma opção marcável (`Checkbox` do DS).
class FormCheckbox extends StatelessWidget {
  const FormCheckbox({
    required this.label,
    required this.on,
    required this.onChanged,
    super.key,
  });

  final String label;
  final bool on;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) =>
      Checkbox(checked: on, onChanged: onChanged, label: Text(label));
}
