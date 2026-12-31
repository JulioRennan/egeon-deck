import 'package:egeon_mobile/core/domain/entities/paired_computer.dart';
import 'package:egeon_mobile/core/domain/entities/pairing_code.dart';
import 'package:egeon_mobile/core/domain/errors/remote_trouble.dart';
import 'package:egeon_mobile/features/pairing/domain/pair_with_computer.dart';
import 'package:egeon_mobile/features/pairing/presentation/cubit/pairing_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class _Failing implements PairWithComputer {
  _Failing(this.trouble);

  final RemoteTrouble trouble;
  var tries = 0;

  @override
  String get deviceName => 'iPhone';

  @override
  Future<PairedComputer> call(
    PairingCode code, {
    required void Function(String computer) onAsking,
  }) async {
    tries++;
    throw trouble;
  }
}

String _code(String letter) {
  final key = letter * 43;
  return 'egeon://pair?v=1&r=wss%3A%2F%2Frelay.teste&h=$key&k=$key&s=$key';
}

void main() {
  test('a câmera parada no mesmo código não tenta sem parar', () async {
    final pair = _Failing(RemoteTrouble.offline);
    final cubit = PairingCubit(pair);
    for (var i = 0; i < 5; i++) {
      await cubit.see(_code('A'));
    }
    expect(pair.tries, 1);
    expect((cubit.state as PairingReady).trouble, RemoteTrouble.offline);

    await cubit.retry();
    expect(pair.tries, 2);

    await cubit.see(_code('B'));
    expect(pair.tries, 3);
  });

  test('só oferece tentar de novo com um código que ainda serve', () async {
    for (final (trouble, again) in [
      (RemoteTrouble.offline, true),
      (RemoteTrouble.away, true),
      (RemoteTrouble.codeRefused, false),
      (RemoteTrouble.declined, false),
    ]) {
      final cubit = PairingCubit(_Failing(trouble));
      await cubit.see(_code('A'));
      expect((cubit.state as PairingReady).canRetry, again, reason: '$trouble');
    }
  });
}
