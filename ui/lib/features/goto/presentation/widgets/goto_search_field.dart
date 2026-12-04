import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/editable.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/kbd.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// A linha da busca: a lupa, o texto sem moldura (a peça inteira é o campo) e
/// o `esc`.
class GotoSearchField extends StatelessWidget {
  const GotoSearchField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;

  static const height = 52.0;
  static const placeholder = 'Ir para bancada, agente ou conversa…';

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.heading.copyWith(
      fontWeight: FontWeight.w400,
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    return SizedBox(
      height: height,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s4),
        child: Row(
          children: [
            EgIcon(EgIcons.search, color: c.textMuted),
            const SizedBox(width: EgeonSpace.s3),
            Expanded(
              child: Stack(
                alignment: Alignment.centerLeft,
                children: [
                  ListenableBuilder(
                    listenable: controller,
                    builder: (context, _) => controller.text.isEmpty
                        ? IgnorePointer(
                            child: Text(
                              placeholder,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: style.copyWith(color: c.textMuted),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  Semantics(
                    label: 'Buscar',
                    child: Editable(
                      controller: controller,
                      focusNode: focusNode,
                      style: style,
                      cursorColor: c.accent,
                      selectionColor: c.termSelection,
                      onChanged: onChanged,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: EgeonSpace.s3),
            const Kbd('esc'),
          ],
        ),
      ),
    );
  }
}
