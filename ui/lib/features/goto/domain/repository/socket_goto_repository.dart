import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/organization_feed.dart';
import '../../../../core/domain/entities/view_mode.dart';
import '../entities/goto_bench.dart';
import '../errors/goto_error.dart';
import 'goto_repository.dart';

/// A paleta falando com o core Rust pelo tópico `workspaces`.
class SocketGotoRepository implements GotoRepository {
  const SocketGotoRepository(this._feed);

  final OrganizationFeed _feed;

  /// Recusa e queda do socket viram [GotoError].
  Future<EgeonMessage> _command(String cmd, EgeonMessage args) => _feed
      .command(cmd, args)
      .failingAs(refused: GotoRefused.new, offline: GotoOffline.new);

  @override
  Stream<List<GotoBench>> watch() => _feed.watch().map(GotoBench.listOf);

  @override
  Future<void> open(String benchId) =>
      _command('open_workbench', {'workbench': benchId});

  @override
  Future<void> showChat(String benchId) => _command('set_workbench', {
    'workbench': benchId,
    'view': ViewMode.chat.wire,
  });
}
