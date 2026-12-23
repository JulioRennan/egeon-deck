import '../../../node/agent/domain/entities/node_form_view.dart';
import '../../../workbench/domain/entities/bench_template.dart';

/// As duas partes da biblioteca, uma por botão do trilho.
enum LibrarySection { components, templates }

/// O tópico `library`: os componentes e os templates salvos (decisão 116).
class Library {
  const Library({this.components = const [], this.templates = const []});

  factory Library.fromMap(Map<String, Object?> map) => Library(
    components: [
      for (final c in (map['components'] as List<Object?>? ?? const []))
        ComponentInfo.fromMap(c! as Map<String, Object?>),
    ],
    templates: [
      for (final t in (map['templates'] as List<Object?>? ?? const []))
        BenchTemplate.fromMap(t! as Map<String, Object?>),
    ],
  );

  final List<ComponentInfo> components;
  final List<BenchTemplate> templates;
}
