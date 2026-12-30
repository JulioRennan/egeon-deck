import '../entities/dictation.dart';
import '../repository/dictation_repository.dart';

/// Ditar para o campo de mensagem.
class Dictate {
  const Dictate(this._repository);
  final DictationRepository _repository;

  Stream<DictationStatus> watch() => _repository.watch();

  Future<void> start(String key) => _repository.start(key);

  Future<void> finish(String key) => _repository.finish(key);

  Future<void> cancel(String key) => _repository.cancel(key);
}
