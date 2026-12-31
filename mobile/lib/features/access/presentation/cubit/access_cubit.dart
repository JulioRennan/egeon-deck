import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/repository/owner_check.dart';

/// O app está aberto para quem o segura?
sealed class AccessState {
  const AccessState();
}

final class AccessGranted extends AccessState {
  const AccessGranted();
}

/// O pedido do sistema está na tela.
final class AccessAsking extends AccessState {
  const AccessAsking({this.noPassword = false});

  /// O que se sabia antes de perguntar: até a resposta, a tela não muda.
  final bool noPassword;
}

final class AccessLocked extends AccessState {
  const AccessLocked({this.noPassword = false});

  /// Sem senha no aparelho o Egeon não abre: quem o pegasse mandaria comandos.
  final bool noPassword;
}

/// Biometria ou senha ao abrir, e de novo depois de um tempo fora.
class AccessCubit extends Cubit<AccessState> {
  AccessCubit(this._owner, {DateTime Function()? now})
    : _now = now ?? DateTime.now,
      super(const AccessLocked());

  static const _grace = Duration(minutes: 1);

  final OwnerCheck _owner;
  final DateTime Function() _now;
  DateTime? _left;

  Future<void> unlock() async {
    final locked = state;
    if (locked is! AccessLocked) return;
    emit(AccessAsking(noPassword: locked.noPassword));
    final answer = await _owner.ask('Para abrir seus terminais');
    if (isClosed) return;
    emit(switch (answer) {
      OwnerAnswer.yes => const AccessGranted(),
      OwnerAnswer.no => const AccessLocked(),
      OwnerAnswer.noPassword => const AccessLocked(noPassword: true),
    });
  }

  void left() {
    if (state is AccessGranted) _left = _now();
  }

  void returned() {
    final left = _left;
    _left = null;
    if (left == null || _now().difference(left) < _grace) return;
    emit(const AccessLocked());
  }
}
