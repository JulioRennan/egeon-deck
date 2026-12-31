import '../entities/voice_conversation.dart';

abstract interface class VoiceRepository {
  /// A conversa inteira a cada mudança; nulo é o modo voz fechado.
  Stream<VoiceConversation?> watch();

  /// Começa de novo com o mesmo agente, depois de uma falha.
  Future<void> start({required String workbenchId, required String nodeId});

  /// Abre a conversa com o Duo; a que houver com outro acaba.
  Future<void> startDuo(String duo);

  Future<void> stop();

  /// Corta a fala do agente: a vez volta a ser sua.
  Future<void> interrupt();

  Future<void> setMuted({required bool on});

  Future<void> chooseVoice(String voice);
}
