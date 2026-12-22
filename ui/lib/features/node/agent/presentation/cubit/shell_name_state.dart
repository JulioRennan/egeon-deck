part of 'shell_name_cubit.dart';

/// O nome que o terminal comum vai ter, com o que está digitado.
sealed class ShellNameState {
  const ShellNameState();
}

/// O core ainda não respondeu.
final class ShellNameWaiting extends ShellNameState {
  const ShellNameWaiting();
}

final class ShellNameKnown extends ShellNameState {
  const ShellNameKnown(this.shell);

  final ShellName shell;
}
