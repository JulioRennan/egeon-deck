/// O jeito de falar com você.
enum DuoTone {
  direct,
  warm,
  formal;

  static DuoTone fromWire(Object? raw) =>
      values.firstWhere((t) => t.name == raw, orElse: () => direct);
}

/// A ficha do Duo: quem ele é, do que cuida e que agente usa.
class DuoProfile {
  const DuoProfile({
    required this.name,
    required this.face,
    required this.projects,
    this.id = '',
    this.workspaces,
    this.limit = defaultLimit,
    this.config,
    this.model,
    this.effort,
    this.routineModel,
    this.maestroModel,
    this.tone = DuoTone.direct,
  });

  static const defaultLimit = 3;

  /// Vazio ao criar: o core escolhe.
  final String id;
  final String name;

  /// O rosto, um id de `duoFaces`.
  final String face;

  /// Ids dos projetos de que ele cuida.
  final List<String> projects;

  /// Os workspaces dados inteiros: o projeto que entrar neles depois também é
  /// dele. Nulo, os que têm todos os projetos marcados.
  final List<String>? workspaces;

  /// Quantas bancadas trabalham ao mesmo tempo; 0 é sem limite.
  final int limit;

  /// A pasta da conta do Claude; nula, a conta padrão.
  final String? config;

  /// Nulo, o padrão do CLI.
  final String? model;
  final String? effort;

  /// O modelo das rotinas; nulo, o mesmo da conversa.
  final String? routineModel;

  /// O modelo do maestro das bancadas que ele abrir; nulo, o mesmo da conversa.
  final String? maestroModel;
  final DuoTone tone;

  factory DuoProfile.fromMap(Map<String, Object?> map) => DuoProfile(
    id: map['id'] as String? ?? '',
    name: map['name']! as String,
    face: map['face'] as String? ?? '',
    projects: [
      for (final p in (map['projects'] as List<Object?>? ?? const []))
        p! as String,
    ],
    workspaces: switch (map['workspaces']) {
      final List<Object?> ids => [for (final id in ids) id! as String],
      _ => null,
    },
    limit: map['limit'] as int? ?? defaultLimit,
    config: map['config'] as String?,
    model: map['model'] as String?,
    effort: map['effort'] as String?,
    routineModel: map['routine_model'] as String?,
    maestroModel: map['maestro_model'] as String?,
    tone: DuoTone.fromWire(map['tone']),
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'face': face,
    'projects': projects,
    'workspaces': ?workspaces,
    'limit': limit,
    if (config != null) 'config': config,
    if (model != null) 'model': model,
    if (effort != null) 'effort': effort,
    'routine_model': ?routineModel,
    'maestro_model': ?maestroModel,
    'tone': tone.name,
  };
}
