import '../../../../core/adapters/dock_badge.dart';
import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/organization_feed.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../entities/shell_snapshot.dart';
import '../errors/home_error.dart';
import 'shell_repository.dart';

/// A casca falando com o core Rust: a bancada na tela é a da aba ativa.
class SocketShellRepository implements ShellRepository {
  const SocketShellRepository(this._feed, this._dock);

  final OrganizationFeed _feed;
  final DockBadge _dock;

  /// Recusa e queda do socket viram [HomeError].
  Future<EgeonMessage> _command(String cmd, [EgeonMessage args = const {}]) =>
      _feed
          .command(cmd, args)
          .failingAs(refused: HomeRefused.new, offline: HomeOffline.new);

  @override
  Stream<ShellSnapshot> watch() =>
      _feed.watch().map(ShellSnapshot.fromOrganization);

  @override
  Future<void> activate(String benchId) =>
      _command('activate_workbench', {'workbench': benchId});

  @override
  Future<void> setPanels(
    String benchId,
    BenchPanels panels, {
    double? filesWidth,
  }) => _command('set_panels', {
    'workbench': benchId,
    ...panels.toMap(),
    'files_width': ?filesWidth,
  });

  @override
  Future<void> splitOpen([String? benchId]) =>
      _command('split_open', {'workbench': ?benchId});

  @override
  Future<void> splitClose(String benchId) =>
      _command('split_close', {'workbench': benchId});

  @override
  Future<void> splitPlace(String benchId, int slot) =>
      _command('split_place', {'workbench': benchId, 'slot': slot});

  /// Os dois botões da cortina "sem acesso" valem para a bancada na tela. O
  /// resultado chega pela releitura do estado: a cortina some quando a pasta
  /// abre.
  @override
  Future<void> showBadge(int count) => _dock.show(count);

  @override
  Future<void> openSettings() => _access('access_open_settings');

  @override
  Future<void> askAccessAgain() => _access('access_ask_again');

  Future<void> _access(String command) async {
    final bench = _feed.last?.activeBench;
    if (bench == null) return;
    await _command(command, {'workbench': bench.id});
  }
}
