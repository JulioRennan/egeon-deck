import 'package:egeon_mobile/app.dart';
import 'package:egeon_mobile/core/adapters/dependencies.dart';
import 'package:egeon_mobile/core/adapters/injector.dart';
import 'package:egeon_mobile/core/domain/repository/device_vault.dart';
import 'package:egeon_mobile/core/domain/repository/owner_check.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_team.dart';

class _Refuses implements OwnerCheck {
  var asked = 0;

  @override
  Future<OwnerAnswer> ask(String reason) async {
    asked++;
    return OwnerAnswer.no;
  }
}

class _Empty implements DeviceVault {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  testWidgets('cancelar a biometria não a pede de novo; voltar de fora, sim', (
    tester,
  ) async {
    final owner = _Refuses();
    setUpDependencies(
      client: designComputer().client,
      vault: _Empty(),
      owner: owner,
    );
    await tester.pumpWidget(const EgeonMobileApp(links: Stream.empty()));
    await tester.pump();
    expect(owner.asked, 1);

    void go(List<AppLifecycleState> states) =>
        states.forEach(tester.binding.handleAppLifecycleStateChanged);

    go([AppLifecycleState.inactive, AppLifecycleState.resumed]);
    await tester.pump();
    expect(owner.asked, 1);

    go([
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]);
    await tester.pump();
    expect(owner.asked, 2);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(Injector.reset);
    await tester.pump(const Duration(minutes: 1));
  });
}
