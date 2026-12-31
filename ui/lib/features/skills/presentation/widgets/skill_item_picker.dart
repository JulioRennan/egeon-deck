import 'package:flutter/widgets.dart';

import '../../../../commons/utils/skill_items.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/text_field.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../commons/widgets/picker_parts.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_tiles.dart';

/// Os itens e as cores para escolher, a partir do [current]. Devolve a escolha,
/// ou nulo se cancelou.
Future<SkillFigure?> showSkillItemPicker(
  BuildContext context, {
  required SkillFigure current,
}) => showFormDialog<SkillFigure>(
  context,
  barrierColor: EgeonColors.veil,
  builder: (_, close) => _ItemPicker(current: current, close: close),
);

class _ItemPicker extends StatefulWidget {
  const _ItemPicker({required this.current, required this.close});

  final SkillFigure current;
  final void Function([SkillFigure? choice]) close;

  @override
  State<_ItemPicker> createState() => _ItemPickerState();
}

class _ItemPickerState extends State<_ItemPicker> {
  late SkillFigure _chosen = widget.current;
  var _query = '';

  static const _gap = 7.0;

  @override
  Widget build(BuildContext context) {
    final query = foldAccents(_query.trim());
    final groups = {
      for (final MapEntry(key: title, value: items) in skillItemGroups.entries)
        title: [
          for (final MapEntry(key: id, value: label) in items.entries)
            if (foldAccents(label).contains(query)) id,
        ],
    }..removeWhere((_, ids) => ids.isEmpty);
    return SkillSheet(
      label: 'Escolher item',
      width: 560,
      children: [
        Row(
          spacing: EgeonSpace.s4,
          children: [
            SkillItem(_chosen, size: 80),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: EgeonSpace.s1,
                children: [
                  Text('Escolher item', style: skillTitle(context)),
                  Text(
                    '${skillItems[_chosen.item] ?? ''} · '
                    '${skillItems.length} itens',
                    style: EgeonType.small.copyWith(
                      color: context.eg.textSecondary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        Flexible(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              TextField(
                key: const ValueKey('item-search'),
                placeholder: 'Buscar: espada, livro, chave…',
                onChanged: (text) => setState(() => _query = text),
              ),
              Flexible(
                child: SizedBox(
                  // Fixa: a busca não faz a janela pular de tamanho.
                  height: 476,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: EgeonSpace.s2),
                    child: _groups(context, groups),
                  ),
                ),
              ),
              IdentityTints(
                label: 'Cor da skill',
                flat: true,
                chosen: _chosen.color,
                onPicked: (color) => setState(
                  () => _chosen = (item: _chosen.item, color: color),
                ),
              ),
            ],
          ),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: EgeonSpace.s2,
          children: [
            Button(
              label: 'Cancelar',
              kind: ButtonKind.ghost,
              flat: true,
              onPressed: widget.close,
            ),
            Button(
              key: const ValueKey('item-use'),
              label: 'Usar este item',
              kind: ButtonKind.primary,
              flat: true,
              onPressed: () => widget.close(_chosen),
            ),
          ],
        ),
      ],
    );
  }

  Widget _groups(BuildContext context, Map<String, List<String>> groups) {
    if (groups.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: EgeonSpace.s8),
        child: Text(
          'Nenhum item com "${_query.trim()}".',
          textAlign: TextAlign.center,
          style: libraryText(context),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: _gap,
      children: [
        for (final (i, group) in groups.entries.indexed) ...[
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
            child: SizedBox(
              height: 16,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 6,
                children: [
                  Text(
                    group.key,
                    style: libraryText(
                      context,
                    ).copyWith(fontWeight: FontWeight.w500),
                  ),
                  Text(
                    '${group.value.length}',
                    style: libraryMeta(context).copyWith(
                      height: 15 / 11,
                      fontFamily: EgeonType.mono,
                      fontFamilyFallback: EgeonType.monoFallback,
                      color: EgeonColors.label,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: _gap,
            runSpacing: _gap,
            children: [
              for (final id in group.value)
                _Option(
                  key: ValueKey('item-$id'),
                  item: id,
                  on: id == _chosen.item,
                  onPressed: () => setState(
                    () => _chosen = (item: id, color: _chosen.color),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Minúsculas e sem acento: "pocao" acha "Poção".
String foldAccents(String text) {
  const from = 'áàâãäéèêëíìîïóòôõöúùûüç';
  const to = 'aaaaaeeeeiiiiooooouuuuc';
  final out = StringBuffer();
  for (final char in text.toLowerCase().split('')) {
    final at = from.indexOf(char);
    out.write(at < 0 ? char : to[at]);
  }
  return out.toString();
}

class _Option extends StatelessWidget {
  const _Option({
    required this.item,
    required this.on,
    required this.onPressed,
    super.key,
  });

  final String item;
  final bool on;
  final VoidCallback onPressed;

  static const size = 56.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: skillItems[item] ?? item,
      child: Semantics(
        selected: on,
        child: Pressable(
          onPressed: onPressed,
          semanticLabel: skillItems[item],
          builder: (context, state) => Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(EgeonRadius.xl),
              color: on
                  ? c.accentSoft
                  : state.hovered
                  ? c.steel
                  : c.graphite,
              border: Border.all(
                color: on ? c.accent : EgeonColors.overlay6,
                width: on ? EgeonBorder.focus : EgeonBorder.hairline,
              ),
            ),
            child: SkillItemImage(item, size: 44),
          ),
        ),
      ),
    );
  }
}
