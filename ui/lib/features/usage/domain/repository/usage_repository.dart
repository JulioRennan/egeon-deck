import '../entities/account_limits.dart';
import '../entities/usage_view.dart';

abstract interface class UsageRepository {
  /// O consumo da bancada [workbenchId]: inteiro a cada mudança.
  Stream<UsageView> watch(String workbenchId);

  /// As contas do Claude.
  Stream<ClaudeAccounts> watchLimits();

  /// Fecha o aviso da semana de [account].
  Future<void> dismissLimitAlert(String account);

  /// Liga ou desliga o aviso da semana, em todas as contas.
  Future<void> setLimitAlerts({required bool on});
}
