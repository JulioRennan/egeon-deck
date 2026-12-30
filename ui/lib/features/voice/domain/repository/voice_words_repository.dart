import '../entities/voice_words.dart';

abstract interface class VoiceWordsRepository {
  /// O dicionário inteiro a cada mudança.
  Stream<VoiceWords> watch();

  Future<void> save(List<VoiceWord> words);

  /// Deixa, ou não, os agentes corrigirem.
  Future<void> allowAgents({required bool on});

  /// Diz a palavra em voz alta, sem guardar.
  Future<void> listen(String spoken, {required String voice});
}
