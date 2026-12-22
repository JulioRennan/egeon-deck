import 'node_skills.dart';
import 'skill_entry.dart';
import 'skill_links.dart';

/// O quadro de skills de uma bancada, inteiro a cada mudança: a biblioteca, os
/// vínculos da bancada e o que vale em cada agente.
class SkillsBoard {
  const SkillsBoard({
    this.library = const [],
    this.workbench = const SkillLinks(),
    this.nodes = const [],
    this.shells = const [],
  });

  factory SkillsBoard.fromMap(Map<String, Object?> map) {
    final all = [
      for (final n in map['nodes'] as List<Object?>? ?? const [])
        n! as Map<String, Object?>,
    ];
    return SkillsBoard(
      library: [
        for (final s in map['library'] as List<Object?>? ?? const [])
          SkillEntry.fromMap(s! as Map<String, Object?>),
      ],
      workbench: SkillLinks.fromMap(map['workbench'] as Map<String, Object?>?),
      nodes: [
        for (final n in all)
          if (n['kind'] != 'shell') NodeSkills.fromMap(n),
      ],
      shells: [
        for (final n in all)
          if (n['kind'] == 'shell') n['node']! as String,
      ],
    );
  }

  final List<SkillEntry> library;
  final SkillLinks workbench;

  /// Os agentes. O shell vem à parte, em [shells]: não recebe skill.
  final List<NodeSkills> nodes;

  /// Os terminais shell da bancada, pelo id.
  final List<String> shells;

  SkillEntry? skill(String name) {
    for (final s in library) {
      if (s.name == name) return s;
    }
    return null;
  }

  NodeSkills? node(String id) {
    for (final n in nodes) {
      if (n.node == id) return n;
    }
    return null;
  }

  Map<String, Object?> toMap() => {
    'library': [for (final s in library) s.toMap()],
    'workbench': workbench.toMap(),
    'nodes': [
      for (final n in nodes) n.toMap(),
      for (final s in shells)
        {
          'node': s,
          'kind': 'shell',
          'linked': <String>[],
          'off': <String>[],
          'delivery': 'none',
          'effective': <Object>[],
          'conflicts': <String>[],
          'pending': <String>[],
          'restart': <String>[],
          'used': <String>[],
        },
    ],
  };
}
