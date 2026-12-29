import '../repository/usage_repository.dart';

/// Liga ou desliga o aviso de que a semana de uma conta está acabando.
class SetLimitAlerts {
  const SetLimitAlerts(this._repository);
  final UsageRepository _repository;

  Future<void> call({required bool on}) => _repository.setLimitAlerts(on: on);
}
