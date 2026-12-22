/// O que pode dar errado ao montar um template.
sealed class TemplateError implements Exception {
  const TemplateError();
}

/// O core recusou, com o texto dele.
class TemplateRefused extends TemplateError {
  const TemplateRefused(this.message);

  final String message;
}

/// O socket caiu no meio do pedido.
class TemplateOffline extends TemplateError {
  const TemplateOffline();
}
