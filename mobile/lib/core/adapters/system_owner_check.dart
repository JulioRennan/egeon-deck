import 'package:local_auth/local_auth.dart';

import '../domain/repository/owner_check.dart';

/// Biometria ou, sem ela, a senha do aparelho.
class SystemOwnerCheck implements OwnerCheck {
  const SystemOwnerCheck();

  @override
  Future<OwnerAnswer> ask(String reason) async {
    try {
      final ok = await LocalAuthentication().authenticate(
        localizedReason: reason,
        persistAcrossBackgrounding: true,
      );
      return ok ? OwnerAnswer.yes : OwnerAnswer.no;
    } on LocalAuthException catch (error) {
      return error.code == LocalAuthExceptionCode.noCredentialsSet
          ? OwnerAnswer.noPassword
          : OwnerAnswer.no;
    }
  }
}

/// Só em build de desenvolvimento (`EGEON_NO_LOCK`): o simulador sem janela não
/// tem quem responda ao pedido do sistema.
class OpenOwnerCheck implements OwnerCheck {
  const OpenOwnerCheck();

  @override
  Future<OwnerAnswer> ask(String reason) async => OwnerAnswer.yes;
}
