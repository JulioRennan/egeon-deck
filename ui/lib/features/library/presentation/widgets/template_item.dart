import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/template_drag.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'template_drag_preview.dart';
import 'template_thumb.dart';

/// Um template na barra: a miniatura, quem são os agentes e quantos nós tem.
/// Não se clica: arrasta-se para o canvas de uma bancada, e o resto está no
/// menu.
class TemplateItem extends StatelessWidget {
  const TemplateItem({
    required this.template,
    required this.menu,
    this.fresh = false,
    super.key,
  });

  final BenchTemplate template;
  final List<MenuElement> menu;
  final bool fresh;

  static const _figure = Size(80, 60);

  static double get textStart => LibraryRow.textStart(_figure.width);

  @override
  Widget build(BuildContext context) {
    final agents = [
      for (final card in template.cards)
        if (card.kind == NodeKind.agent) card.id,
    ].join(', ');
    final count = _count;
    final row = LibraryRow(
      name: template.name,
      figure: TemplateThumb(template, size: _figure),
      details: [
        if (agents.isNotEmpty)
          Text(
            agents,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: libraryText(context),
          ),
        if (count.isNotEmpty) Text(count, style: libraryMeta(context)),
      ],
      menu: menu,
      fresh: fresh,
    );
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: Draggable<TemplateDrag>(
        data: TemplateDrag(
          name: template.name,
          nodes: [for (final card in template.cards) card.id],
          linked: template.links.isNotEmpty,
          preview: TemplateDragPreview.sizeOf(template),
        ),
        dragAnchorStrategy: (_, _, _) => _grip,
        feedback: TemplateDragPreview(template),
        childWhenDragging: LibraryDragSlot(
          key: ValueKey('template-drag-slot-${template.name}'),
          child: row,
        ),
        child: row,
      ),
    );
  }

  /// Onde o ponteiro segura a prévia.
  static const _grip = Offset(18, 22);

  String get _count => [
    if (template.agents > 0)
      template.agents == 1 ? '1 agente' : '${template.agents} agentes',
    if (template.shells > 0)
      template.shells == 1 ? '1 terminal' : '${template.shells} terminais',
  ].join(' · ');
}
