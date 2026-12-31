// O app inteiro contra um computador de verdade, pelo relay: parear, conversar,
// permitir, abrir o terminal. Quem sobe o relay e o core é quem o roda; o link
// de pareamento entra por `--dart-define=EGEON_PAIR=egeon://pair?…`. Cada
// `SHOT <nome>` no log é a hora de fotografar a tela, e cada `CUE <nome>`, a de
// criar uma bancada, derrubar ou subir o relay e revogar o acesso.
import 'dart:async';

import 'package:egeon_mobile/app.dart';
import 'package:egeon_mobile/core/adapters/dependencies.dart';
import 'package:egeon_mobile/core/adapters/injector.dart';
import 'package:egeon_mobile/core/domain/repository/device_vault.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _link = String.fromEnvironment('EGEON_PAIR');

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('do pareamento ao terminal', (tester) async {
    Future<void> rest(int ms) => tester.pump(Duration(milliseconds: ms));
    Future<void> shot(String name) async {
      await rest(900);
      debugPrint('SHOT $name');
      await rest(2200);
    }

    Future<void> until(Finder what, {int seconds = 20}) async {
      for (var i = 0; i < seconds * 5; i++) {
        if (what.evaluate().isNotEmpty) return;
        await rest(200);
      }
      debugPrint('SHOT falhou');
      await rest(2000);
      fail('não apareceu: $what');
    }

    Future<void> tap(String key) async {
      await until(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await rest(500);
    }

    setUpDependencies();
    await inject<DeviceVault>().forget();
    final links = StreamController<Uri>();
    await tester.pumpWidget(EgeonMobileApp(links: links.stream));

    await until(find.byKey(const ValueKey('pairing-switch')));
    await shot('1-parear');
    links.add(Uri.parse(_link));
    await until(find.text('Parear'));
    await shot('2-confirmar');
    await tester.tap(find.text('Parear'));
    await until(find.textContaining('Agora confirme'));
    await shot('3-no-computador');

    await until(find.byKey(const ValueKey('tab-benches')));
    await tap('tab-benches');
    await until(find.textContaining('Loja nova'));
    await shot('4-bancadas');

    // O que nasce no computador aparece aqui sem ninguém pedir.
    expect(find.text('Nasceu agora'), findsNothing);
    debugPrint('CUE new-bench');
    await until(find.text('Nasceu agora'));
    await shot('5-nasceu');

    await tester.ensureVisible(find.text('Loja nova'));
    await tester.tap(find.text('Loja nova'));
    await until(find.byKey(const ValueKey('composer')));
    await shot('6-conversa-vazia');
    await tester.enterText(
      find.byKey(const ValueKey('composer')),
      'Arruma o total do carrinho quando o cupom venceu',
    );
    // O teclado sobe e leva o botão junto.
    await rest(1500);
    await tap('send');
    await until(find.byKey(const ValueKey('permission-card')));
    FocusManager.instance.primaryFocus?.unfocus();
    await shot('7-permissao');
    await tap('allow');
    await until(find.textContaining('12 testes', findRichText: true));
    await shot('8-resposta');

    await tap('side-canvas');
    await shot('9-canvas');
    await tap('side-queue');
    await shot('10-fila');
    await tap('side-chat');
    await tester.longPress(find.byKey(const ValueKey('to-claude')));
    await until(find.byKey(const ValueKey('open-terminal')));
    await shot('11-ficha');
    await tap('open-terminal');
    await until(find.byKey(const ValueKey('terminal-line')));
    await shot('12-terminal');
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('back')).last);
      await rest(900);
    }
    await tap('tab-library');
    await shot('13-biblioteca');
    await tap('tab-home');
    await shot('14-inicio');

    debugPrint('CUE relay-down');
    final lost = find.byKey(const ValueKey('lost-computer'));
    await until(lost);
    await shot('15-sem-relay');
    debugPrint('CUE relay-up');
    for (var i = 0; i < 200 && lost.evaluate().isNotEmpty; i++) {
      await rest(200);
    }
    expect(lost, findsNothing);
    await shot('16-voltou');
    debugPrint('CUE revoke');
    await until(find.textContaining('não tem mais acesso'));
    await shot('17-revogado');
  });
}
