part of 'routine_form_cubit.dart';

sealed class RoutineFormState {
  const RoutineFormState();

  bool get isBusy => this is RoutineTrying || this is RoutineSaving;
}

final class RoutineEditing extends RoutineFormState {
  const RoutineEditing();
}

/// Lê e pergunta ao modelo, como rodaria na hora marcada.
final class RoutineTrying extends RoutineFormState {
  const RoutineTrying();
}

final class RoutineTried extends RoutineFormState {
  const RoutineTried(this.result);

  final DuoRoutineTried result;
}

final class RoutineSaving extends RoutineFormState {
  const RoutineSaving();
}

final class RoutineFailed extends RoutineFormState {
  const RoutineFailed(this.error);

  final DuoError error;
}
