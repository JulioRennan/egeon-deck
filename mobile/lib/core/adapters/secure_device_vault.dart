import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../domain/entities/paired_computer.dart';
import '../domain/repository/device_vault.dart';
import 'noise.dart';
import 'relay_proof.dart';

/// O cofre no Keychain do iOS e no Keystore do Android. Só com o aparelho
/// desbloqueado, e sem ir para outro aparelho no backup.
class SecureDeviceVault implements DeviceVault {
  const SecureDeviceVault();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accountName: 'dev.duckcoder.egeondeck.mobile',
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );
  static const _keys = 'keys';
  static const _computer = 'computer';
  static const _guard = 'guard';
  static const _unit = 'unit';

  @override
  Future<DeviceKeys> keys() async {
    final unit = await _ownUnit();
    final saved = await _storage.read(key: _keys);
    if (saved != null) {
      final map = jsonDecode(saved) as Map<String, Object?>;
      return DeviceKeys(
        identity: decodeKey(map['identity']! as String),
        noise: decodeKey(map['noise']! as String),
        unit: unit,
      );
    }
    final fresh = DeviceKeys(
      identity: randomKey(),
      noise: randomKey(),
      unit: unit,
    );
    await _storage.write(
      key: _keys,
      value: jsonEncode({
        'identity': encodeKey(fresh.identity),
        'noise': encodeKey(fresh.noise),
      }),
    );
    return fresh;
  }

  /// Sorteado uma vez. No iPhone o Keychain o guarda mesmo se o app for
  /// apagado; no Android ele vai embora com o app.
  Future<String> _ownUnit() async {
    final saved = await _storage.read(key: _unit);
    if (saved != null) return saved;
    final fresh = encodeKey(randomKey());
    await _storage.write(key: _unit, value: fresh);
    return fresh;
  }

  @override
  Future<PairedComputer?> computer() async {
    final saved = await _storage.read(key: _computer);
    if (saved == null) return null;
    final map = jsonDecode(saved) as Map<String, Object?>;
    return PairedComputer(
      name: map['name']! as String,
      relay: map['relay']! as String,
      room: map['room']! as String,
      key: map['key']! as String,
    );
  }

  @override
  Future<void> remember(PairedComputer computer) => _storage.write(
    key: _computer,
    value: jsonEncode({
      'name': computer.name,
      'relay': computer.relay,
      'room': computer.room,
      'key': computer.key,
    }),
  );

  @override
  Future<bool> guarded() async => await _storage.read(key: _guard) != null;

  @override
  Future<void> guard({required bool on}) => on
      ? _storage.write(key: _guard, value: '1')
      : _storage.delete(key: _guard);

  @override
  Future<void> forget() async {
    await _storage.delete(key: _computer);
    await _storage.delete(key: _keys);
  }
}
