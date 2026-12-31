import '../entities/voice_words.dart';
import '../repository/voice_words_repository.dart';

/// Ver, corrigir e ouvir o dicionário de pronúncia. Quem confere se a palavra
/// serve é o core.
class EditVoiceWords {
  const EditVoiceWords(this._repository);

  final VoiceWordsRepository _repository;

  Stream<VoiceWords> watch() => _repository.watch();

  Future<void> add(VoiceWords book, VoiceWord word) =>
      _repository.save([...book.words, word]);

  Future<void> change(VoiceWords book, VoiceWord word) => _repository.save([
    for (final w in book.words) w.word == word.word ? word : w,
  ]);

  Future<void> remove(VoiceWords book, String word) => _repository.save([
    for (final w in book.words)
      if (w.word != word) w,
  ]);

  Future<void> allowAgents({required bool on}) =>
      _repository.allowAgents(on: on);

  Future<void> listen(String spoken, {required String voice}) =>
      _repository.listen(spoken, voice: voice);
}
