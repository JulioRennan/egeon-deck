/// A ficha do Duo: quem ele é, do que cuida e que agente usa.
class DuoProfile {
  const DuoProfile({
    required this.name,
    required this.face,
    required this.projects,
    this.id = '',
    this.config,
    this.model,
    this.effort,
  });

  /// Vazio ao criar: o core escolhe.
  final String id;
  final String name;

  /// O rosto, um id de `duoFaces`.
  final String face;

  /// Ids dos projetos de que ele cuida.
  final List<String> projects;

  /// A pasta da conta do Claude; nula, a conta padrão.
  final String? config;

  /// Nulo, o padrão do CLI.
  final String? model;
  final String? effort;

  factory DuoProfile.fromMap(Map<String, Object?> map) => DuoProfile(
    id: map['id'] as String? ?? '',
    name: map['name']! as String,
    face: map['face'] as String? ?? '',
    projects: [
      for (final p in (map['projects'] as List<Object?>? ?? const []))
        p! as String,
    ],
    config: map['config'] as String?,
    model: map['model'] as String?,
    effort: map['effort'] as String?,
  );

  Map<String, Object?> toMap() => {
    'id': id,
    'name': name,
    'face': face,
    'projects': projects,
    if (config != null) 'config': config,
    if (model != null) 'model': model,
    if (effort != null) 'effort': effort,
  };
}
