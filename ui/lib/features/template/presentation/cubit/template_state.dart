part of 'template_cubit.dart';

/// O modo canvas do template: fechado, abrindo, ou com um template na tela.
sealed class TemplateState {
  const TemplateState();
}

final class TemplateClosed extends TemplateState {
  const TemplateClosed();
}

/// Pedido ao core, sem o que mostrar ainda: a bancada continua na tela.
final class TemplateOpening extends TemplateState {
  const TemplateOpening();
}

sealed class TemplateOnScreen extends TemplateState {
  const TemplateOnScreen(this.draft, this.board);

  /// O id do template aberto no core.
  final String draft;
  final TemplateBoard board;
}

final class TemplateEditing extends TemplateOnScreen {
  const TemplateEditing(super.draft, super.board);
}

/// Acabou de salvar: só leitura, até se editar de novo.
final class TemplateReading extends TemplateOnScreen {
  const TemplateReading(super.draft, super.board);
}
