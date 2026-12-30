import 'dart:typed_data';

import '../entities/paired_computer.dart';

/// As chaves deste celular: uma o identifica no relay, a outra cifra.
class DeviceKeys {
  const DeviceKeys({required this.identity, required this.noise});

  final Uint8List identity;
  final Uint8List noise;
}

/// O cofre do sistema (Keychain, Keystore): as chaves e o computador pareado.
abstract interface class DeviceVault {
  /// As chaves, criadas na primeira vez.
  Future<DeviceKeys> keys();

  Future<PairedComputer?> computer();
  Future<void> remember(PairedComputer computer);

  /// Se permitir pede a biometria antes.
  Future<bool> guarded();
  Future<void> guard({required bool on});

  /// Esquece o computador e as chaves: parear de novo é aparelho novo.
  Future<void> forget();
}
