import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/bench_thumb.dart';
import '../../../../theme/egeon_colors.dart';

/// A miniatura de um template.
class TemplateThumb extends StatelessWidget {
  const TemplateThumb(this.template, {required this.size, super.key});

  final BenchTemplate template;
  final Size size;

  @override
  Widget build(BuildContext context) => BenchThumb(
    cards: template.crew,
    links: template.links,
    color: agentIdentity(template.name).color(context.eg),
    size: size,
  );
}
