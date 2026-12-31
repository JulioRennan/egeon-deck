import '../../../../core/adapters/egeon_socket_client.dart';
import '../entities/voice_conversation.dart';
import '../errors/voice_error.dart';
import 'voice_repository.dart';

/// O modo voz no core Rust, pelo tópico `voice_mode`.
class SocketVoiceRepository implements VoiceRepository {
  const SocketVoiceRepository(this._client);

  final EgeonSocketClient _client;

  Future<EgeonMessage> _request(String cmd, [EgeonMessage args = const {}]) =>
      _client
          .request(cmd, args)
          .failingAs(refused: VoiceRefused.new, offline: VoiceOffline.new);

  @override
  Stream<VoiceConversation?> watch() =>
      _client.subscribe('voice_mode').map((event) {
        final mode = event['voice_mode'] as Map<String, Object?>?;
        return mode == null ? null : VoiceConversation.fromMap(mode);
      });

  @override
  Future<void> start({required String workbenchId, required String nodeId}) =>
      _request('voice_mode_start', {'workbench': workbenchId, 'node': nodeId});

  @override
  Future<void> startDuo(String duo) => _request('voice_mode_duo', {'duo': duo});

  @override
  Future<void> stop() => _request('voice_mode_stop');

  @override
  Future<void> interrupt() => _request('voice_mode_interrupt');

  @override
  Future<void> setMuted({required bool on}) =>
      _request('voice_mode_mute', {'on': on});

  @override
  Future<void> chooseVoice(String voice) =>
      _request('voice_mode_voice', {'voice': voice});
}
