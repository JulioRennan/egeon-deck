import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_tokens.dart';
import '../../theme/egeon_type.dart';
import 'eg/menu.dart';
import 'eg/popover.dart';
import 'eg/pressable.dart';

/// Uma linha das Configurações (decisão 135): o nome, o que ela faz e, à
/// direita, o controle.
class SettingsRow extends StatelessWidget {
  const SettingsRow(this.title, {required this.control, this.about, super.key});

  final String title;
  final String? about;
  final Widget control;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s4),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s4,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: EgeonSpace.s05,
              children: [
                Text(
                  title,
                  style: EgeonType.label.copyWith(
                    fontWeight: FontWeight.w400,
                    color: c.textPrimary,
                    decoration: TextDecoration.none,
                  ),
                ),
                if (about case final about?)
                  Text(
                    about,
                    style: EgeonType.small.copyWith(
                      color: c.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
              ],
            ),
          ),
          control,
        ],
      ),
    );
  }
}

class SettingsOption<T> {
  const SettingsOption(this.value, this.label, {this.desc});

  final T value;
  final String label;
  final String? desc;
}

/// O valor escolhido, num botão que abre as opções.
class SettingsChoice<T> extends StatelessWidget {
  const SettingsChoice({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.placeholder = 'Escolher',
    super.key,
  });

  final String label;
  final T value;
  final List<SettingsOption<T>> options;
  final ValueChanged<T> onChanged;
  final String placeholder;

  static const _menuWidth = 260.0;

  void _show(BuildContext context) {
    final box = context.findRenderObject()! as RenderBox;
    showMenu(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      placement: PopoverPlacement.bottomEnd,
      width: _menuWidth,
      items: [
        for (final o in options)
          MenuItem(
            o.label,
            desc: o.desc,
            checked: o.value == value,
            onSelected: () => onChanged(o.value),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final current = options.where((o) => o.value == value).firstOrNull;
    final text = current?.label ?? placeholder;
    return Pressable(
      onPressed: options.isEmpty ? null : () => _show(context),
      semanticLabel: '$label: $text',
      builder: (context, s) => Container(
        height: EgeonSize.row,
        constraints: const BoxConstraints(maxWidth: _menuWidth),
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3),
        decoration: BoxDecoration(
          color: s.hovered ? EgeonColors.float : c.steel,
          borderRadius: BorderRadius.circular(EgeonRadius.md),
        ),
        child: Center(
          widthFactor: 1,
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(
              fontWeight: FontWeight.w500,
              color: s.enabled ? c.textPrimary : c.textMuted,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    );
  }
}
