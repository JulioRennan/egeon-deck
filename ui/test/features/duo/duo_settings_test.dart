import 'dart:async';

import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_line.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_profile.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_screen_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/page/duo_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/pump_duo.dart';

void main() {
  late FakeDuoRepository repository;
  late List<String> asked;
  setUp(() {
    asked = [];
    repository = FakeDuoRepository(
      organization: duoOrganization([duoBench('b1', 'chat-rapido')]),
    );
  });

  Future<DuoScreenCubit> open(
    WidgetTester tester,
    List<Duo> duos, {
    Size size = const Size(1400, 1600),
  }) async {
    repository.duos = duos;
    final screen = await pumpDuo(
      tester,
      repository,
      DuoPage(onBench: asked.add, onCreate: () => asked.add('criar')),
      open: duos.first.id,
      size: size,
    );
    await tester.tap(byKey('duo-settings'));
    await settleDuo(tester);
    await settleDuo(tester);
    return screen;
  }

  Future<void> press(WidgetTester tester, String key) async {
    await tester.ensureVisible(byKey(key));
    await tester.tap(byKey(key));
    await settleDuo(tester);
  }

  group('a configuração', () {
    testWidgets('fica no lugar da conversa, e volta a ela', (tester) async {
      final screen = await open(tester, [duoWith()]);
      expect(byKey('duo-composer'), findsNothing);
      expect(screen.state, isA<DuoScreenSettings>());
      await press(tester, 'duo-settings-back');
      expect(byKey('duo-composer'), findsOneWidget);
    });

    testWidgets('cada mudança vale na hora, com o resto como estava', (
      tester,
    ) async {
      await open(tester, [duoWith(limit: 5)]);
      await press(tester, 'duo-settings-limit-more');
      expect(repository.calls, ['update egeon']);
      expect(repository.profile!.limit, 6);
      expect(repository.profile!.projects, ['p1']);
      expect(repository.profile!.workspaces, isEmpty);
      await press(tester, 'duo-settings-limit-off');
      expect(repository.profile!.limit, 0);
      expect(find.text('Sem limite'), findsOneWidget);
      await press(tester, 'duo-settings-limit-on');
      expect(repository.profile!.limit, DuoProfile.defaultLimit);
      await tester.tap(find.text('Acolhedor'));
      await settleDuo(tester);
      expect(repository.profile!.tone, DuoTone.warm);
      await press(tester, 'duo-settings-face');
      await press(tester, 'duo-face-fenix');
      expect(repository.profile!.face, 'fenix');
    });

    testWidgets('o nome vale quando você para de escrever', (tester) async {
      await open(tester, [duoWith()]);
      await tester.enterText(byKey('duo-settings-name'), 'Egeonzinho');
      await tester.pump(const Duration(milliseconds: 100));
      expect(repository.calls, isEmpty);
      await tester.pump(const Duration(seconds: 1));
      await settleDuo(tester);
      expect(repository.profile!.name, 'Egeonzinho');
    });

    testWidgets('sair logo depois de escrever não perde o nome', (
      tester,
    ) async {
      await open(tester, [duoWith()]);
      await tester.enterText(byKey('duo-settings-name'), 'Egeonzinho');
      await press(tester, 'duo-settings-back');
      expect(repository.profile?.name, 'Egeonzinho');
    });

    testWidgets('duas mudanças seguidas chegam as duas', (tester) async {
      await open(tester, [duoWith()]);
      final gate = repository.gate = Completer<void>();
      await press(tester, 'duo-settings-limit-more');
      await press(tester, 'duo-settings-limit-more');
      expect(repository.calls, ['update egeon']);
      gate.complete();
      await settleDuo(tester);
      expect(repository.calls, ['update egeon', 'update egeon']);
      expect(repository.profile!.limit, 5);
    });

    testWidgets('a recusa diz por quê e a tela volta ao que vale', (
      tester,
    ) async {
      repository.refuse = 'Esse projeto já é do Aurora';
      await open(tester, [duoWith()]);
      await press(tester, 'duo-settings-limit-more');
      expect(byKey('duo-settings-error'), findsOneWidget);
      expect(tester.widget<Text>(byKey('duo-settings-limit')).data, '3');
    });

    testWidgets('sem projeto, avisa e não manda nada', (tester) async {
      await open(tester, [duoWith()]);
      await press(tester, 'duo-scope-p1');
      expect(byKey('duo-settings-no-project'), findsOneWidget);
      expect(repository.calls, isEmpty);
      await press(tester, 'duo-scope-p2');
      expect(repository.profile!.projects, ['p2']);
    });

    testWidgets('a memória é a mesma da aba, e dá para apagar', (tester) async {
      await open(tester, [
        duoWith(
          memory: const [
            DuoFact(number: 3, text: 'Commits em português', at: 1),
          ],
        ),
      ]);
      expect(find.text('Commits em português'), findsOneWidget);
      await press(tester, 'duo-forget-3');
      expect(repository.calls, ['forget egeon/3']);
    });

    testWidgets('apagar pergunta antes', (tester) async {
      await open(tester, [duoWith()]);
      await press(tester, 'duo-settings-dismiss');
      expect(repository.calls, isEmpty);
      await tester.tap(find.text('Apagar').last);
      await settleDuo(tester);
      expect(repository.calls, ['dismiss egeon']);
    });

    testWidgets('estreita, cabe em uma coluna', (tester) async {
      await open(tester, [duoWith()], size: const Size(640, 900));
      expect(tester.takeException(), isNull);
      expect(find.text('Escopo'), findsOneWidget);
    });
  });

  testWidgets('seus Duos: o que espera você em cima, e cada um abre', (
    tester,
  ) async {
    final duos = [
      duoWith(
        jobs: [
          jobWith(
            'menu',
            title: 'Menu novo',
            state: DuoJobState.asking,
            question: 'Some ou volta?',
            workbench: 'b1',
          ),
          jobWith('a', state: DuoJobState.queued),
        ],
      ),
      duoWith(id: 'aurora', name: 'Aurora', projects: ['p2'], limit: 0),
    ];
    final screen = await open(tester, duos);
    screen.showAll();
    await settleDuo(tester);
    expect(find.text('Seus Duos'), findsOneWidget);
    expect(find.text('Some ou volta?'), findsOneWidget);
    expect(find.text('até 3 trabalhando'), findsOneWidget);
    expect(find.text('sem limite'), findsOneWidget);
    expect(find.text('1 na fila'), findsOneWidget);

    await press(tester, 'duo-all-create');
    expect(asked, ['criar']);
    await press(tester, 'duo-all-settings-aurora');
    expect(screen.state, isA<DuoScreenSettings>());
    expect(screen.state.duo, 'aurora');
    screen.showAll();
    await settleDuo(tester);
    await press(tester, 'duo-all-job-menu');
    expect((screen.state as DuoScreenOpen).job, 'menu');
  });
}
