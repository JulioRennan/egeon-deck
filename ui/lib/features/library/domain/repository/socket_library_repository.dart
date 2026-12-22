import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../entities/library.dart';
import '../errors/library_error.dart';
import 'library_repository.dart';

/// O tópico `library` e os comandos `duplicate_*` e `remove_*` dele.
class SocketLibraryRepository implements LibraryRepository {
  const SocketLibraryRepository(this._client);

  final EgeonSocketClient _client;

  Future<EgeonMessage> _request(String cmd, String name) => _client
      .request(cmd, {'name': name})
      .failingAs(refused: LibraryRefused.new, offline: LibraryOffline.new);

  static String _item(LibrarySection section) => switch (section) {
    LibrarySection.components => 'component',
    LibrarySection.templates => 'template',
  };

  @override
  Stream<Library> watch() =>
      _client.subscribe('library').parsed('library', Library.fromMap);

  @override
  Future<String> duplicate(LibrarySection section, String name) async {
    final reply = await _request('duplicate_${_item(section)}', name);
    return reply['name'] as String? ?? name;
  }

  @override
  Future<void> remove(LibrarySection section, String name) =>
      _request('remove_${_item(section)}', name);
}
