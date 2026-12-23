/// O item e a cor escolhidos para a skill (decisão 120), como o core os grava:
/// o id do item e o nome da cor de identidade.
class SkillLook {
  const SkillLook({required this.item, required this.color});

  factory SkillLook.fromMap(Map<String, Object?> map) => SkillLook(
    item: map['item'] as String? ?? '',
    color: map['color'] as String? ?? '',
  );

  /// Ausente quando ninguém escolheu.
  static SkillLook? tryParse(Object? raw) =>
      raw is Map<String, Object?> ? SkillLook.fromMap(raw) : null;

  final String item;
  final String color;

  Map<String, Object?> toMap() => {'item': item, 'color': color};
}
