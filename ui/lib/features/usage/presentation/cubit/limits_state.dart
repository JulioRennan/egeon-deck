part of 'limits_cubit.dart';

sealed class LimitsState {
  const LimitsState();
}

/// Nenhum agente contou ainda quanto da conta foi usado.
final class LimitsUnknown extends LimitsState {
  const LimitsUnknown();
}

final class LimitsShown extends LimitsState {
  const LimitsShown(this.accounts, {this.weekAlerts = true});

  /// Nunca vazia, em ordem de nome.
  final List<AccountLimits> accounts;

  /// O aviso da semana está ligado.
  final bool weekAlerts;
}
