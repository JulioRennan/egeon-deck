import 'package:egeon_mobile/core/domain/repository/owner_check.dart';
import 'package:egeon_mobile/features/access/presentation/cubit/access_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class _Owner implements OwnerCheck {
  var answer = OwnerAnswer.yes;

  @override
  Future<OwnerAnswer> ask(String reason) async => answer;
}

void main() {
  late _Owner owner;
  late DateTime now;
  late AccessCubit access;

  setUp(() {
    owner = _Owner();
    now = DateTime(2026);
    access = AccessCubit(owner, now: () => now);
  });
  tearDown(() => access.close());

  test('nasce fechado e abre com o dono', () async {
    expect(access.state, isA<AccessLocked>());
    await access.unlock();
    expect(access.state, isA<AccessGranted>());
  });

  test('sem senha no celular, não abre', () async {
    owner.answer = OwnerAnswer.noPassword;
    await access.unlock();
    expect(
      access.state,
      isA<AccessLocked>().having((s) => s.noPassword, 'noPassword', isTrue),
    );
  });

  test('conferir de novo não troca a tela antes da resposta', () async {
    owner.answer = OwnerAnswer.noPassword;
    await access.unlock();
    owner.answer = OwnerAnswer.yes;
    final asked = access.unlock();
    expect(
      access.state,
      isA<AccessAsking>().having((s) => s.noPassword, 'noPassword', isTrue),
    );
    await asked;
    expect(access.state, isA<AccessGranted>());
  });

  test('fecha de novo depois de um minuto fora', () async {
    await access.unlock();
    access.left();
    now = now.add(const Duration(seconds: 59));
    access.returned();
    expect(access.state, isA<AccessGranted>());
    access.left();
    now = now.add(const Duration(seconds: 60));
    access.returned();
    expect(access.state, isA<AccessLocked>());
  });
}
