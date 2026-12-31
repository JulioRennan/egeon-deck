import 'package:egeon_client/features/workbench/domain/entities/bench_template.dart';

import '../../../../commons/utils/wire.dart';

import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';

/// Uma bancada na tela do Duo: o desenho dela e quem faz o quê agora.
class DuoDrawing {
  const DuoDrawing({
    required this.workbench,
    this.cards = const [],
    this.links = const [],
    this.working = const {},
    this.asking = const {},
  });

  final String workbench;

  /// Os agentes e os terminais, no lugar que têm no canvas.
  final List<TemplateCard> cards;
  final List<EdgeLink> links;

  /// Os agentes que trabalham agora, e os que esperam você.
  final Set<String> working;
  final Set<String> asking;

  factory DuoDrawing.fromMap(Map<String, Object?> map) {
    Set<String> ids(String key) => {
      for (final id in (map[key] as List<Object?>? ?? const [])) id! as String,
    };
    return DuoDrawing(
      workbench: map['workbench']! as String,
      cards: mapList(map['cards'], TemplateCard.fromMap),
      links: mapList(map['links'], EdgeLink.fromMap),
      working: ids('working'),
      asking: ids('asking'),
    );
  }
}
