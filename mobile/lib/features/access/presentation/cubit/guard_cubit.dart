import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/repository/device_vault.dart';
import '../../../../core/domain/repository/owner_check.dart';

/// Se permitir algo no computador pede a biometria antes.
class GuardCubit extends Cubit<bool> {
  GuardCubit(this._vault, this._owner) : super(false) {
    _loaded = _load();
  }

  final DeviceVault _vault;
  final OwnerCheck _owner;
  late final Future<void> _loaded;

  Future<void> _load() async {
    final on = await _vault.guarded();
    if (!isClosed) emit(on);
  }

  /// Desligar também pede: senão quem pegasse o celular aberto desligaria.
  Future<void> set({required bool on}) async {
    if (!await _isOwner()) return;
    await _vault.guard(on: on);
    if (!isClosed) emit(on);
  }

  /// Pode mandar [answer]? Negar nunca pede.
  Future<bool> lets(String? answer) async {
    // Este cubit pode nascer neste mesmo toque: sem esperar o cofre, o primeiro
    // "Permitir" passaria sem biometria.
    await _loaded;
    if (!state || (answer != 'allow' && answer != 'always')) return true;
    return _isOwner();
  }

  Future<bool> _isOwner() async =>
      await _owner.ask('Para permitir no computador') == OwnerAnswer.yes;
}
