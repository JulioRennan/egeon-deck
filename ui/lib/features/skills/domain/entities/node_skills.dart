import 'skill_links.dart';

/// Como as skills chegam ao agente: pela pasta, ao vivo; por índice no system
/// prompt, ao reiniciar; ou nada, quando o nó tem comando próprio.
enum SkillDelivery {
  live('live'),
  promptIndex('index'),
  none('none');

  const SkillDelivery(this.wire);

  /// Como o core escreve.
  final String wire;

  static SkillDelivery parse(Object? raw) =>
      values.firstWhere((d) => d.wire == raw, orElse: () => SkillDelivery.live);
}

/// De onde uma skill que vale no nó veio.
enum SkillOrigin {
  node,
  workbench,
  global,
  imported,
  repo;

  static SkillOrigin parse(Object? raw) => switch (raw) {
    'workbench' => SkillOrigin.workbench,
    'global' => SkillOrigin.global,
    'imported' => SkillOrigin.imported,
    'repo' => SkillOrigin.repo,
    _ => SkillOrigin.node,
  };
}

class EffectiveSkill {
  const EffectiveSkill(this.name, this.from);

  factory EffectiveSkill.fromMap(Map<String, Object?> map) =>
      EffectiveSkill(map['name']! as String, SkillOrigin.parse(map['from']));

  final String name;
  final SkillOrigin from;

  Map<String, Object?> toMap() => {'name': name, 'from': from.name};
}

/// As skills de um agente da bancada: o que ele vincula e desliga, e o que o
/// core Rust calculou que vale ali.
class NodeSkills {
  const NodeSkills({
    required this.node,
    this.links = const SkillLinks(),
    this.delivery = SkillDelivery.live,
    this.effective = const [],
    this.conflicts = const [],
    this.pending = const [],
    this.used = const [],
    this.restart = const [],
  });

  factory NodeSkills.fromMap(Map<String, Object?> map) => NodeSkills(
    node: map['node']! as String,
    links: SkillLinks.fromMap(map),
    delivery: SkillDelivery.parse(map['delivery']),
    effective: [
      for (final e in map['effective'] as List<Object?>? ?? const [])
        EffectiveSkill.fromMap(e! as Map<String, Object?>),
    ],
    conflicts: [
      for (final c in map['conflicts'] as List<Object?>? ?? const [])
        c! as String,
    ],
    pending: [
      for (final p in map['pending'] as List<Object?>? ?? const [])
        p! as String,
    ],
    used: [
      for (final u in map['used'] as List<Object?>? ?? const []) u! as String,
    ],
    restart: [
      for (final r in map['restart'] as List<Object?>? ?? const [])
        r! as String,
    ],
  );

  final String node;
  final SkillLinks links;
  final SkillDelivery delivery;
  final List<EffectiveSkill> effective;
  final List<String> conflicts;

  /// O que mudou nele e ele ainda não recebeu: vale na próxima mensagem.
  final List<String> pending;

  /// O que ele usou na conversa atual.
  final List<String> used;

  /// O que ele desligou e só deixa de valer quando o terminal reiniciar: a
  /// ferramenta lê as skills de fora do Egeon ao abrir.
  final List<String> restart;

  Map<String, Object?> toMap() => {
    'node': node,
    ...links.toMap(),
    'delivery': delivery.wire,
    'effective': [for (final e in effective) e.toMap()],
    'conflicts': conflicts,
    'pending': pending,
    'used': used,
    'restart': restart,
    'kind': 'agent',
  };
}
