import '../../../../core/adapters/egeon_socket_client.dart';
import '../entities/dictation.dart';
import '../errors/chat_error.dart';
import 'dictation_repository.dart';

/// O ditado no core Rust, pelo tópico `dictation`.
class SocketDictationRepository implements DictationRepository {
  const SocketDictationRepository(this._client);

  final EgeonSocketClient _client;

  Future<void> _request(String cmd, String key) => _client
      .request(cmd, {'key': key})
      .failingAs(refused: ChatRefused.new, offline: ChatOffline.new);

  @override
  Stream<DictationStatus> watch() => _client
      .subscribe('dictation')
      .map(
        (event) => DictationStatus.fromMap(
          event['dictation']! as Map<String, Object?>,
        ),
      );

  @override
  Future<void> start(String key) => _request('dictation_start', key);

  @override
  Future<void> finish(String key) => _request('dictation_finish', key);

  @override
  Future<void> cancel(String key) => _request('dictation_cancel', key);
}
