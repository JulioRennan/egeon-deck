import '../repository/usage_repository.dart';

/// Fecha o aviso da semana de uma conta; ele só volta na seguinte.
class DismissLimitAlert {
  const DismissLimitAlert(this._repository);
  final UsageRepository _repository;

  Future<void> call(String account) => _repository.dismissLimitAlert(account);
}
