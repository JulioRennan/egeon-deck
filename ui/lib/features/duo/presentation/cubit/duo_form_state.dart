part of 'duo_form_cubit.dart';

/// O formulário do Duo. O que se escolhe fica na janela; aqui, o que depende do
/// core.
sealed class DuoFormState {
  const DuoFormState(this.agent);

  /// Os modelos, os esforços e as contas; nulo até o core responder.
  final DuoAgentChoices? agent;

  bool get isSaving => this is DuoFormSaving;
}

final class DuoFormEditing extends DuoFormState {
  const DuoFormEditing([super.agent]);
}

/// Ao criar, espera o agente responder à pergunta de teste.
final class DuoFormSaving extends DuoFormState {
  const DuoFormSaving(super.agent);
}

/// Não foi: por quê, nas palavras do core.
final class DuoFormFailed extends DuoFormState {
  const DuoFormFailed(super.agent, this.error);

  final DuoError error;
}
