import '../entities/account_limits.dart';
import '../repository/usage_repository.dart';

class WatchLimits {
  const WatchLimits(this._repository);
  final UsageRepository _repository;

  Stream<ClaudeAccounts> call() => _repository.watchLimits();
}
