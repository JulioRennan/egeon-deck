import '../entities/duo_job.dart';
import '../repository/duo_repository.dart';

/// O que você diz e decide na tela do Duo.
class TalkToDuo {
  const TalkToDuo(this._repository);

  final DuoRepository _repository;

  Future<void> say(String duo, String text) => _repository.say(duo, text);

  /// Responde a pergunta de uma tarefa.
  Future<void> answer(String duo, String job, String text) =>
      _repository.answer(duo, job, text);

  Future<void> move(String duo, String job, DuoMove move) =>
      _repository.move(duo, job, move);

  /// Tira um combinado da memória.
  Future<void> forget(String duo, int fact) => _repository.forget(duo, fact);

  Future<void> look(String? duo) => _repository.look(duo);

  Stream<void> reconnections() => _repository.reconnections();

  Future<void> openLink(String url) => _repository.openLink(url);
}
