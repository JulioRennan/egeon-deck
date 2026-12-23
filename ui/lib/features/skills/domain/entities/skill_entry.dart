import 'skill_look.dart';

/// De onde a skill vem. Só a [egeon] se edita, apaga, vincula ou desliga: as
/// outras o CLI já carrega sozinho e a lista só as mostra.
enum SkillSource {
  egeon,
  imported,
  repo;

  static SkillSource parse(Object? raw) => switch (raw) {
    'imported' => SkillSource.imported,
    'repo' => SkillSource.repo,
    _ => SkillSource.egeon,
  };
}

/// Uma skill da biblioteca, como o tópico `skills/<bancada>` a manda.
class SkillEntry {
  const SkillEntry({
    required this.name,
    this.description = '',
    this.source = SkillSource.egeon,
    this.global = false,
    this.config,
    this.files = const ['SKILL.md'],
    this.elsewhere = const [],
    this.look,
  });

  factory SkillEntry.fromMap(Map<String, Object?> map) => SkillEntry(
    name: map['name']! as String,
    description: map['description'] as String? ?? '',
    source: SkillSource.parse(map['source']),
    global: map['global'] as bool? ?? false,
    config: map['config'] as String?,
    files: [
      for (final file in map['files'] as List<Object?>? ?? const [])
        file! as String,
    ],
    elsewhere: [
      for (final place in map['elsewhere'] as List<Object?>? ?? const [])
        place! as String,
    ],
    look: SkillLook.tryParse(map['look']),
  );

  final String name;
  final String description;
  final SkillSource source;
  final bool global;

  /// A pasta de config de onde uma importada veio.
  final String? config;
  final List<String> files;

  /// As outras bancadas em que ela está vinculada: `bancada` (a bancada
  /// inteira) ou `bancada/nó`. Só a [SkillSource.egeon] tem.
  final List<String> elsewhere;

  /// O item e a cor escolhidos; nulo, saem do nome.
  final SkillLook? look;

  bool get editable => source == SkillSource.egeon;

  Map<String, Object?> toMap() => {
    'name': name,
    'description': description,
    'source': source.name,
    'global': global,
    'config': ?config,
    'files': files,
    'elsewhere': elsewhere,
    'look': ?look?.toMap(),
  };
}
