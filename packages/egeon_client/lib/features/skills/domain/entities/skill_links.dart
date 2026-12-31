/// O que uma bancada (ou um nó) vincula e o que desliga das globais.
class SkillLinks {
  const SkillLinks({this.linked = const [], this.off = const []});

  factory SkillLinks.fromMap(Map<String, Object?>? map) =>
      SkillLinks(linked: _names(map?['linked']), off: _names(map?['off']));

  final List<String> linked;
  final List<String> off;

  Map<String, Object?> toMap() => {'linked': linked, 'off': off};
}

List<String> _names(Object? raw) => [
  for (final name in raw as List<Object?>? ?? const []) name! as String,
];
