import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/form_kit.dart';
import '../../domain/entities/bench_template.dart';

/// Os templates de bancada, um só marcado. Com [offersEmpty], "Começar vazia"
/// vai na frente e [chosen] nulo é ela.
class TemplatePickList extends StatelessWidget {
  const TemplatePickList({
    required this.templates,
    required this.chosen,
    required this.onChoose,
    this.offersEmpty = true,
    this.height = 110,
    super.key,
  });

  static const empty = 'Começar vazia';

  final List<BenchTemplate> templates;
  final String? chosen;
  final ValueChanged<String?> onChoose;
  final bool offersEmpty;
  final double height;

  @override
  Widget build(BuildContext context) {
    final names = <String?>[
      if (offersEmpty) null,
      for (final template in templates) template.name,
    ];
    return PickList(
      keyPrefix: 'template',
      height: height,
      items: [
        if (offersEmpty) empty,
        for (final template in templates)
          '${template.name} · ${template.nodes} '
              '${template.nodes == 1 ? 'nó' : 'nós'}',
      ],
      selected: {names.indexOf(chosen)},
      onToggle: (row) => onChoose(names[row]),
    );
  }
}
