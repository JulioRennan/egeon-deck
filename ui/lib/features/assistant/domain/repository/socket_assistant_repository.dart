import '../../../../core/adapters/egeon_socket_client.dart';
import '../entities/assistant_settings.dart';
import '../errors/assistant_error.dart';
import 'assistant_repository.dart';

class SocketAssistantRepository implements AssistantRepository {
  const SocketAssistantRepository(this._client);

  final EgeonSocketClient _client;

  /// Recusa e queda do socket viram [AssistantError].
  Future<EgeonMessage> _request(String cmd, [EgeonMessage args = const {}]) =>
      _client
          .request(cmd, args)
          .failingAs(
            refused: AssistantRefused.new,
            offline: AssistantOffline.new,
          );

  @override
  Future<AssistantSettings> settings() async =>
      AssistantSettings.fromMap(await _request('assistant_settings'));

  @override
  Future<void> choose(AssistantChoice choice) =>
      _request('set_assistant', choice.toMap());
}
