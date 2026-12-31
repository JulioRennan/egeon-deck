import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';

const _columns = 3;
const _gap = 10.0;

/// Os templates em cartões, um só marcado; "Sem template" vai na frente e
/// [chosen] nulo é ele.
class NewBenchTemplates extends StatelessWidget {
  const NewBenchTemplates({
    required this.templates,
    required this.chosen,
    required this.onChoose,
    super.key,
  });

  final List<BenchTemplate> templates;
  final String? chosen;
  final ValueChanged<String?> onChoose;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _Card(
        key: const ValueKey('template-none'),
        name: 'Sem template',
        meta: 'bancada vazia',
        selected: chosen == null,
        onPressed: () => onChoose(null),
      ),
      for (final template in templates)
        _Card(
          key: ValueKey('template-${template.name}'),
          name: template.name,
          meta: _meta(template),
          selected: chosen == template.name,
          onPressed: () => onChoose(template.name),
        ),
    ];
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - (_columns - 1) * _gap) / _columns;
        return Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (final card in cards) SizedBox(width: width, child: card),
          ],
        );
      },
    );
  }

  /// "3 agentes · 2 terminais"; navegador e fila entram como "outro".
  static String _meta(BenchTemplate t) {
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final others = t.nodes - t.agents - t.shells;
    final parts = [
      if (t.agents > 0) count(t.agents, 'agente', 'agentes'),
      if (t.shells > 0) count(t.shells, 'terminal', 'terminais'),
      if (others > 0) count(others, 'outro', 'outros'),
    ];
    return parts.isEmpty ? 'vazio' : parts.join(' · ');
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.name,
    required this.meta,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  final String name;
  final String meta;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      checked: selected,
      inMutuallyExclusiveGroup: true,
      child: Pressable(
        onPressed: onPressed,
        semanticLabel: name,
        builder: (context, state) => Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected ? c.accentSoft : c.carbon,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? c.accent
                  : state.hovered
                  ? c.lineHover
                  : c.line,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.small.copyWith(
                  color: c.textPrimary,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: EgeonType.caption.copyWith(
                  letterSpacing: 0,
                  color: c.textMuted,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
