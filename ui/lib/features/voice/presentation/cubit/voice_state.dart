part of 'voice_cubit.dart';

sealed class VoiceState {
  const VoiceState();
}

/// Fora do modo voz: nada na tela.
final class VoiceClosed extends VoiceState {
  const VoiceClosed();
}

final class VoiceOpen extends VoiceState {
  const VoiceOpen(this.conversation);
  final VoiceConversation conversation;
}
