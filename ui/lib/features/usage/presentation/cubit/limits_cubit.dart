import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/usage/domain/entities/account_limits.dart';
import 'package:egeon_client/features/usage/domain/errors/usage_error.dart';
import 'package:egeon_client/features/usage/domain/usecase/dismiss_limit_alert.dart';
import 'package:egeon_client/features/usage/domain/usecase/set_limit_alerts.dart';
import 'package:egeon_client/features/usage/domain/usecase/watch_limits.dart';

part 'limits_state.dart';

/// Os limites das contas do Claude, os mesmos em qualquer bancada.
class LimitsCubit extends Cubit<LimitsState> {
  LimitsCubit({
    required WatchLimits watch,
    required this._dismiss,
    required this._alerts,
  }) : super(const LimitsUnknown()) {
    _subscription = watch().listen(
      (seen) => emit(
        seen.accounts.isEmpty
            ? const LimitsUnknown()
            : LimitsShown(seen.accounts, weekAlerts: seen.weekAlerts),
      ),
    );
  }

  final DismissLimitAlert _dismiss;
  final SetLimitAlerts _alerts;
  StreamSubscription<ClaudeAccounts>? _subscription;

  /// Fecha o aviso da semana; quem o tira da tela é o próximo estado do core.
  Future<void> dismiss(AccountLimits account) async {
    try {
      await _dismiss(account.account);
    } on UsageError {
      // O aviso continua na tela, e dá para fechar de novo.
    }
  }

  /// Liga ou desliga o aviso da semana; a chave anda com o estado do core.
  Future<void> setWeekAlerts({required bool on}) async {
    try {
      await _alerts(on: on);
    } on UsageError {
      // A chave fica onde estava.
    }
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
