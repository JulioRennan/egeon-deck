import '../entities/duo_job.dart';
import '../repository/duo_repository.dart';

/// O que você diz e decide na tela do Duo.
class TalkToDuo {
  const TalkToDuo(this._repository);

  final DuoRepository _repository;

  Future<void> say(String duo, String text, {List<String> images = const []}) =>
      _repository.say(duo, text, images: images);

  /// Deixa com ele uma bancada que já existe.
  Future<void> adopt(String duo, String workbench) =>
      _repository.adopt(duo, workbench);

  /// Responde a pergunta de uma tarefa.
  Future<void> answer(String duo, String job, String text) =>
      _repository.answer(duo, job, text);

  Future<void> move(String duo, String job, DuoMove move) =>
      _repository.move(duo, job, move);

  /// Abre o resultado de uma tarefa ao lado; sem [job], fecha.
  Future<void> show(String duo, String? job) => _repository.show(duo, job);

  Future<void> check(String duo, String job, int check, {required bool seen}) =>
      _repository.check(duo, job, check, seen: seen);

  Future<List<DuoHappened>> history(String duo, String job) =>
      _repository.history(duo, job);

  /// Tira algo da memória; com [back], põe de volta.
  Future<void> forget(String duo, int fact, {bool back = false}) =>
      _repository.forget(duo, fact, back: back);

  Future<void> look(String? duo) => _repository.look(duo);

  Stream<void> reconnections() => _repository.reconnections();

  Future<void> openLink(String url) => _repository.openLink(url);
}
