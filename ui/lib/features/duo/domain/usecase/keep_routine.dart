import '../entities/duo_routine.dart';
import '../repository/duo_repository.dart';

/// As rotinas do Duo: guardar, testar, parar, rodar agora e tirar.
class KeepRoutine {
  const KeepRoutine(this._repository);

  final DuoRepository _repository;

  /// Sem [routine], nasce uma nova.
  Future<void> save(String duo, DuoRoutineForm form, {String? routine}) =>
      _repository.saveRoutine(duo, form, routine: routine);

  /// Roda uma vez, sem guardar nada.
  Future<DuoRoutineTried> attempt(
    String duo,
    DuoRoutineForm form, {
    String? routine,
  }) => _repository.tryRoutine(duo, form, routine: routine);

  Future<void> act(String duo, String routine, DuoRoutineAction action) =>
      _repository.actOnRoutine(duo, routine, action);
}
