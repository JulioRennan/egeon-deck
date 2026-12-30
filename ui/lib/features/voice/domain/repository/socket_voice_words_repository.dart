import '../../../../core/adapters/egeon_socket_client.dart';
import '../entities/voice_words.dart';
import '../errors/voice_error.dart';
import 'voice_words_repository.dart';

/// O dicionário de pronúncia no core Rust, pelo tópico `voice_words`.
class SocketVoiceWordsRepository implements VoiceWordsRepository {
  const SocketVoiceWordsRepository(this._client);

  final EgeonSocketClient _client;

  Future<EgeonMessage> _request(String cmd, EgeonMessage args) => _client
      .request(cmd, args)
      .failingAs(refused: VoiceRefused.new, offline: VoiceOffline.new);

  @override
  Stream<VoiceWords> watch() => _client
      .subscribe('voice_words')
      .map(
        (event) =>
            VoiceWords.fromMap(event['voice_words']! as Map<String, Object?>),
      );

  @override
  Future<void> save(List<VoiceWord> words) => _request('set_voice_words', {
    'words': [for (final w in words) w.toMap()],
  });

  @override
  Future<void> allowAgents({required bool on}) =>
      _request('voice_words_agents', {'on': on});

  @override
  Future<void> listen(String spoken, {required String voice}) =>
      _request('try_voice_word', {'spoken': spoken, 'voice': voice});
}
