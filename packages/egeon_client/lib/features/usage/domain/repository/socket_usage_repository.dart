import '../../../../core/adapters/egeon_socket_client.dart';
import '../../../../core/adapters/event_parsing.dart';
import '../entities/account_limits.dart';
import '../entities/usage_view.dart';
import '../errors/usage_error.dart';
import 'usage_repository.dart';

/// O consumo de uma bancada falando com o core Rust: o tópico
/// `workbench/<id>/usage` traz a pastilha e o painel prontos, inteiros a cada
/// mudança.
class SocketUsageRepository implements UsageRepository {
  const SocketUsageRepository(this._client);

  final EgeonSocketClient _client;

  @override
  Stream<UsageView> watch(String workbenchId) => _client
      .subscribe('workbench/$workbenchId/usage')
      .parsed(
        'workbench/$workbenchId/usage',
        UsageView.fromMap,
        fallback: (_) => const UsageView(),
      );

  @override
  Stream<ClaudeAccounts> watchLimits() => _client
      .subscribe('limits')
      .parsed(
        'limits',
        ClaudeAccounts.fromMap,
        fallback: (_) => const ClaudeAccounts(),
      );

  /// Recusa e queda do socket viram [UsageError].
  Future<void> _command(String cmd, EgeonMessage args) => _client
      .request(cmd, args)
      .failingAs(refused: UsageRefused.new, offline: UsageOffline.new);

  @override
  Future<void> dismissLimitAlert(String account) =>
      _command('dismiss_limit_alert', {'account': account});

  @override
  Future<void> setLimitAlerts({required bool on}) =>
      _command('limit_alerts', {'on': on});
}
