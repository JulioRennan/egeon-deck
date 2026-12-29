import '../entities/voice_conversation.dart';
import '../repository/voice_repository.dart';

/// Os gestos do painel do modo voz.
class DriveVoice {
  const DriveVoice(this._repository);
  final VoiceRepository _repository;

  Future<void> restart(VoiceConversation conversation) => _repository.start(
    workbenchId: conversation.workbenchId,
    nodeId: conversation.nodeId,
  );

  Future<void> stop() => _repository.stop();

  Future<void> interrupt() => _repository.interrupt();

  Future<void> setMuted({required bool on}) => _repository.setMuted(on: on);

  Future<void> chooseVoice(String voice) => _repository.chooseVoice(voice);
}
