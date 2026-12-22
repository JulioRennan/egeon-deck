part of 'form_name_cubit.dart';

/// O nome que o terminal vai ter, com o que está no formulário.
sealed class FormNameState {
  const FormNameState();
}

/// O core ainda não respondeu.
final class FormNameWaiting extends FormNameState {
  const FormNameWaiting();
}

final class FormNameKnown extends FormNameState {
  const FormNameKnown(this.name);

  final FormName name;
}
