import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/duo_routine.dart';
import '../../domain/errors/duo_error.dart';
import '../../domain/usecase/keep_routine.dart';

part 'routine_form_state.dart';

/// Qual rotina o formulário mexe; sem [routine], uma nova.
typedef RoutineTarget = ({String duo, String? routine});

class RoutineFormCubit extends Cubit<RoutineFormState> {
  RoutineFormCubit(this._target, this._routines)
    : super(const RoutineEditing());

  final RoutineTarget _target;
  final KeepRoutine _routines;

  Future<void> attempt(DuoRoutineForm form) => _run(
    const RoutineTrying(),
    () async => RoutineTried(
      await _routines.attempt(_target.duo, form, routine: _target.routine),
    ),
  );

  /// Verdadeiro, o core guardou.
  Future<bool> save(DuoRoutineForm form) =>
      _run(const RoutineSaving(), () async {
        await _routines.save(_target.duo, form, routine: _target.routine);
        return const RoutineEditing();
      });

  Future<bool> remove() async {
    final routine = _target.routine;
    if (routine == null) return false;
    return _run(const RoutineSaving(), () async {
      await _routines.act(_target.duo, routine, DuoRoutineAction.remove);
      return const RoutineEditing();
    });
  }

  Future<bool> _run(
    RoutineFormState during,
    Future<RoutineFormState> Function() command,
  ) async {
    if (state.isBusy) return false;
    emit(during);
    try {
      emit(await command());
      return true;
    } on DuoError catch (error) {
      emit(RoutineFailed(error));
      return false;
    }
  }

  /// Mexeu no formulário: o teste e o erro de antes já não valem.
  void edited() {
    if (state is RoutineTried || state is RoutineFailed) {
      emit(const RoutineEditing());
    }
  }

  @override
  void emit(RoutineFormState state) {
    // Fechar a janela não desfaz o que já foi pedido.
    if (!isClosed) super.emit(state);
  }
}
