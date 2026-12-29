part of 'assistant_cubit.dart';

sealed class AssistantState {
  const AssistantState();
}

final class AssistantLoading extends AssistantState {
  const AssistantLoading();
}

/// Não deu para ler a escolha.
final class AssistantUnavailable extends AssistantState {
  const AssistantUnavailable(this.error);

  final AssistantError error;
}

final class AssistantReady extends AssistantState {
  const AssistantReady(this.settings);

  final AssistantSettings settings;
}

/// O core não gravou a troca: os campos voltam ao que vale.
final class AssistantNotSaved extends AssistantReady {
  const AssistantNotSaved(super.settings, this.error);

  final AssistantError error;
}
