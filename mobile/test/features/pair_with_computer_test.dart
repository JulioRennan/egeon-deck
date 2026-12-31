import 'dart:io';

import 'package:egeon_mobile/core/adapters/noise.dart';
import 'package:egeon_mobile/core/adapters/relay_proof.dart';
import 'package:egeon_mobile/core/domain/entities/pairing_code.dart';
import 'package:egeon_mobile/core/domain/errors/remote_trouble.dart';
import 'package:egeon_mobile/core/domain/repository/device_vault.dart';
import 'package:egeon_mobile/features/pairing/domain/pair_with_computer.dart';
import 'package:flutter_test/flutter_test.dart';

class _Vault implements DeviceVault {
  @override
  Future<DeviceKeys> keys() async => DeviceKeys(
    identity: randomKey(),
    noise: randomKey(),
    unit: encodeKey(randomKey()),
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('o relay de dentro do computador não é culpa da internet', () async {
    // Uma porta que acabou de fechar: ninguém atende nela.
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = server.port;
    await server.close();
    final key = encodeKey(randomKey());
    final pair = PairWithComputer(_Vault(), deviceName: 'iPhone')(
      PairingCode(
        relay: 'ws://127.0.0.1:$port',
        room: key,
        key: key,
        secret: key,
        computer: 'Mac',
      ),
      onAsking: (_) {},
    );
    await expectLater(pair, throwsA(RemoteTrouble.relayInside));
  });
}
