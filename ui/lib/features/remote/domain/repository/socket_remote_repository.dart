import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../entities/remote_access.dart';
import '../errors/remote_error.dart';
import 'remote_repository.dart';

class SocketRemoteRepository implements RemoteRepository {
  const SocketRemoteRepository(this._client);

  final EgeonSocketClient _client;

  /// Recusa e queda do socket viram [RemoteError].
  Future<void> _command(String cmd, EgeonMessage args) => _client
      .request(cmd, args)
      .failingAs(refused: RemoteRefused.new, offline: RemoteOffline.new);

  @override
  Stream<RemoteAccess> watch() => _client
      .subscribe('remote')
      .parsed(
        'remote',
        RemoteAccess.fromMap,
        fallback: (_) => const RemoteAccess(),
      );

  @override
  Future<void> change({
    bool? enabled,
    String? relay,
    String? accessKey,
    bool? keepAwake,
  }) => _command('remote_set', {
    'enabled': ?enabled,
    'relay': ?relay,
    'access_key': ?accessKey,
    'keep_awake': ?keepAwake,
  });

  @override
  Future<void> test(String relay, {String? accessKey}) =>
      _command('remote_test', {'relay': relay, 'access_key': ?accessKey});

  @override
  Future<void> pair({required bool on}) => _command('remote_pair', {'on': on});

  @override
  Future<void> confirm({required bool accept}) =>
      _command('remote_confirm', {'accept': accept});

  @override
  Future<void> rename(String device, String name) =>
      _command('remote_rename', {'device': device, 'name': name});

  @override
  Future<void> revoke(String device) =>
      _command('remote_revoke', {'device': device});

  @override
  Future<void> disconnect(String device) =>
      _command('remote_disconnect', {'device': device});
}
