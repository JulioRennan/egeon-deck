import 'package:egeon_deck/commons/widgets/eg/tool_button.dart';
import 'package:egeon_deck/core/adapters/chrome_logins.dart';
import 'package:egeon_deck/features/preview/presentation/cubit/chrome_logins_cubit.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/chrome_logins_button.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/fake_chrome_logins.dart';
import '../../support/hand_cursor.dart';

void main() {
  late FakeChromeLogins chrome;
  late int reloads;

  setUp(() {
    chrome = FakeChromeLogins(
      found: const [
        ChromeProfile(directory: 'Default', name: 'Pessoal', email: 'eu@x.y'),
        ChromeProfile(directory: 'Profile 1', name: 'Trabalho'),
      ],
    );
    reloads = 0;
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      egHost(
        BlocProvider(
          create: (_) => ChromeLoginsCubit(profileId: 'P', logins: chrome),
          child: ChromeLoginsButton(onImported: () => reloads++),
        ),
      ),
    );
    await tester.pump();
  }

  final button = find.byKey(const ValueKey('web-chrome'));
  ToolButton tool(WidgetTester tester) => tester.widget<ToolButton>(button);

  Future<void> open(WidgetTester tester) async {
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('importa o perfil escolhido, recarrega a página e fica ligado', (
    tester,
  ) async {
    await mount(tester);
    expect(tool(tester).selected, isFalse);
    await open(tester);
    expect(find.text('Importar os logins do Chrome'), findsOneWidget);
    expect(find.text('eu@x.y'), findsOneWidget);
    expect(find.text('Limpar logins importados'), findsNothing);
    expectHandOnEveryClickable(tester);

    await choose(tester, 'Trabalho');
    expect(chrome.asked, ['link P Profile 1']);
    expect(reloads, 1);
    expect(find.text('Logins de Trabalho na prévia'), findsOneWidget);
    expect(tool(tester).selected, isTrue);
    await tester.pump(const Duration(seconds: 5));

    await open(tester);
    expect(find.text('Logins do Chrome · em dia agora'), findsOneWidget);
    await choose(tester, 'Sincronizar agora');
    expect(chrome.asked.last, 'sync P');
    await tester.pump(const Duration(seconds: 5));

    await open(tester);
    await choose(tester, 'Parar de sincronizar');
    expect(tool(tester).selected, isFalse);
    await open(tester);
    await choose(tester, 'Limpar logins importados');
    expect(chrome.asked.sublist(2), ['unlink P', 'clear P']);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('chaveiro negado: diz o que fazer e não recarrega', (
    tester,
  ) async {
    chrome.failure = ChromeFailure.keychain;
    await mount(tester);
    await open(tester);
    await choose(tester, 'Pessoal');
    expect(find.text('Os logins não vieram'), findsOneWidget);
    expect(find.textContaining('Sempre permitir'), findsOneWidget);
    expect(reloads, 0);
    expect(tool(tester).selected, isFalse);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('segue a sincronização de fundo', (tester) async {
    await mount(tester);
    chrome.push(const ChromeLinkStatus(name: 'Pessoal', running: true));
    await tester.pump();
    await tester.pump();
    expect(tool(tester).onPressed, isNull);
    chrome.push(
      const ChromeLinkStatus(
        directory: 'Default',
        name: 'Pessoal',
        active: true,
        failure: ChromeFailure.keychain,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(tool(tester).tooltip, 'A sincronização com o Chrome parou');
    expect(tool(tester).selected, isFalse);
  });

  testWidgets('sem Chrome, o menu diz', (tester) async {
    chrome.found = const [];
    await mount(tester);
    await open(tester);
    expect(find.text('Nenhum perfil do Chrome neste Mac'), findsOneWidget);
  });
}
