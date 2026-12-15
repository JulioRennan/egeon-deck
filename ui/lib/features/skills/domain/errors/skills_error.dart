/// O que pode dar errado num comando de skill.
sealed class SkillsError implements Exception {
  const SkillsError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class SkillsRefused extends SkillsError {
  const SkillsRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A conexão com o core caiu antes da resposta.
final class SkillsOffline extends SkillsError {
  const SkillsOffline();
}
