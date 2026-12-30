import 'dart:ui';

import '../../../../core/domain/entities/workbench_node.dart';
import '../../../canvas/domain/entities/edge_link.dart';

/// Um template de bancada (`templates.json`): o que o seletor do formulário
/// oferece. Só o nome vai ao `create_workbench`; o resto é o que o core diz dele.
class BenchTemplate {
  const BenchTemplate({
    required this.name,
    this.nodes = 0,
    this.agents = 0,
    this.shells = 0,
    this.basePath,
    this.view,
    this.cards = const [],
    this.links = const [],
  });

  factory BenchTemplate.fromMap(Map<String, Object?> map) => BenchTemplate(
    name: map['name']! as String,
    nodes: (map['nodes'] as num?)?.toInt() ?? 0,
    agents: (map['agents'] as num?)?.toInt() ?? 0,
    shells: (map['shells'] as num?)?.toInt() ?? 0,
    basePath: map['base_path'] as String?,
    view: map['view'] as String?,
    cards: [
      for (final c in (map['cards'] as List<Object?>? ?? const []))
        TemplateCard.fromMap(c! as Map<String, Object?>),
    ],
    links: [
      for (final l in (map['links'] as List<Object?>? ?? const []))
        EdgeLink.fromMap(l! as Map<String, Object?>),
    ],
  );

  final String name;
  final int nodes;

  /// Quantos dos nós são agentes, e quantos são terminais comuns.
  final int agents;
  final int shells;

  /// A pasta do projeto que o molde usava; valor inicial ao criar.
  final String? basePath;
  final String? view;

  /// Os nós no lugar deles.
  final List<TemplateCard> cards;

  /// Quem a miniatura mostra: os agentes e os terminais comuns.
  List<TemplateCard> get crew => [
    for (final card in cards)
      if (card.kind == NodeKind.agent || card.kind == NodeKind.shell) card,
  ];

  /// Quem aciona quem (decisão 117).
  final List<EdgeLink> links;
}

/// Um nó do template, com o que a miniatura desenha.
class TemplateCard {
  const TemplateCard({
    required this.id,
    required this.kind,
    required this.frame,
    this.avatar,
    this.color,
    this.description,
    this.agent,
    this.model,
    this.maestro = false,
  });

  factory TemplateCard.fromMap(Map<String, Object?> map) {
    final frame = map['frame']! as Map<String, Object?>;
    double at(String key) => (frame[key]! as num).toDouble();
    return TemplateCard(
      id: map['id']! as String,
      kind: NodeKind.fromWire(map['type']),
      avatar: map['avatar'] as String?,
      color: map['color'] as String?,
      description: map['description'] as String?,
      agent: map['agent'] as String?,
      model: map['model'] as String?,
      maestro: map['maestro'] as bool? ?? false,
      frame: Rect.fromLTWH(at('x'), at('y'), at('w'), at('h')),
    );
  }

  final String id;
  final NodeKind kind;
  final String? avatar;
  final String? color;

  /// O que faz, o CLI e o modelo com nome de gente. Nulos num core mais antigo.
  final String? description;
  final String? agent;
  final String? model;
  final bool maestro;
  final Rect frame;
}
