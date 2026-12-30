import 'skill_look.dart';

/// Um arquivo da skill: o `SKILL.md` vem sem o frontmatter, que é do core.
class SkillFile {
  const SkillFile(this.path, this.text);

  factory SkillFile.fromMap(Map<String, Object?> map) =>
      SkillFile(map['path']! as String, map['text'] as String? ?? '');

  static const main = 'SKILL.md';

  final String path;
  final String text;

  Map<String, Object?> toMap() => {'path': path, 'text': text};
}

/// A skill inteira, como `skill_read` responde e `skill_save` recebe.
class SkillDocument {
  const SkillDocument({
    required this.name,
    this.description = '',
    this.global = false,
    this.editable = true,
    this.files = const [SkillFile(SkillFile.main, '')],
    this.look,
  });

  factory SkillDocument.fromMap(Map<String, Object?> map) => SkillDocument(
    name: map['name']! as String,
    description: map['description'] as String? ?? '',
    global: map['global'] as bool? ?? false,
    editable: (map['source'] as String? ?? 'egeon') == 'egeon',
    files: [
      for (final f in map['files'] as List<Object?>? ?? const [])
        SkillFile.fromMap(f! as Map<String, Object?>),
    ],
    look: SkillLook.tryParse(map['look']),
  );

  final String name;
  final String description;
  final bool global;

  /// Só a skill do Egeon se salva; as importadas e as do repositório só se lêem.
  final bool editable;
  final List<SkillFile> files;

  /// O item e a cor. Ao salvar, nulo deixa os que ela tem.
  final SkillLook? look;

  String get body {
    for (final f in files) {
      if (f.path == SkillFile.main) return f.text;
    }
    return '';
  }
}
