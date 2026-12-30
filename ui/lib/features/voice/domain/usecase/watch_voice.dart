import '../entities/voice_conversation.dart';
import '../repository/voice_repository.dart';

class WatchVoice {
  const WatchVoice(this._repository);
  final VoiceRepository _repository;

  Stream<VoiceConversation?> call() => _repository.watch();
}
