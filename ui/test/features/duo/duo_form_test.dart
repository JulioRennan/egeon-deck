import 'dart:async';

import 'package:egeon_deck/commons/widgets/eg/button.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_form.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/pump_duo.dart';

void main() {
  late FakeDuoRepository repository;
  setUp(() => repository = FakeDuoRepository(organization: duoOrganization()));

  /// Abre o formulário e guarda no que ele deu.
  Future<List<String?>> open(WidgetTester tester, {Duo? duo}) async {
    final results = <String?>[];
    if (duo != null) repository.duos = [duo];
    await pumpDuo(
      tester,
      repository,
      Builder(
        builder: (context) => GestureDetector(
          onTap: () async => results.add(await showDuoForm(context, duo: duo)),
          child: const Text('abrir'),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await settleDuo(tester);
    await settleDuo(tester);
    return results;
  }

  bool enabled(WidgetTester tester, String key) =>
      tester.widget<Button>(byKey(key)).onPressed != null;

  Future<void> next(WidgetTester tester) async {
    await tester.tap(byKey('duo-form-next'));
    await settleDuo(tester);
  }

  testWidgets('três passos, e cada um pede o seu', (tester) async {
    final results = await open(tester);
    expect(enabled(tester, 'duo-form-next'), isFalse, reason: 'sem nome');
    await tester.enterText(byKey('duo-form-name'), 'Aurora');
    await tester.tap(byKey('duo-face-fenix'));
    await tester.pump();
    await next(tester);

    expect(enabled(tester, 'duo-form-next'), isFalse, reason: 'sem projeto');
    await tester.tap(byKey('duo-scope-p1'));
    await tester.pump();
    await next(tester);

    expect(find.text('Claude Code'), findsOneWidget);
    expect(find.text('Criar Aurora'), findsOneWidget);
    final gate = repository.gate = Completer<void>();
    await tester.tap(byKey('duo-form-next'));
    await tester.pump();
    expect(
      find.textContaining('Fazendo uma pergunta de teste'),
      findsOneWidget,
      reason: 'só fecha quando ele nascer',
    );
    gate.complete();
    await settleDuo(tester);

    final profile = repository.profile!;
    expect((profile.name, profile.face), ('Aurora', 'fenix'));
    expect(profile.projects, ['p1']);
    expect(byKey('duo-form-next'), findsNothing);
    expect(results, ['Aurora']);
  });

  testWidgets('marcar o workspace marca os projetos que existem', (
    tester,
  ) async {
    await open(tester);
    await tester.enterText(byKey('duo-form-name'), 'Egeon');
    await tester.pump();
    await next(tester);
    await tester.tap(byKey('duo-scope-w1'));
    await tester.pump();
    await tester.tap(byKey('duo-scope-p3'), warnIfMissed: false);
    await tester.pump();
    await next(tester);
    await tester.tap(byKey('duo-form-next'));
    await settleDuo(tester);
    expect(repository.profile!.projects, ['p1', 'p2']);
  });

  testWidgets('a busca acha pelo projeto e pelo workspace', (tester) async {
    await open(tester);
    await tester.enterText(byKey('duo-form-name'), 'Egeon');
    await tester.pump();
    await next(tester);
    await tester.enterText(byKey('duo-scope-search'), 'site');
    await tester.pump();
    expect(byKey('duo-scope-p2'), findsOneWidget);
    expect(byKey('duo-scope-p1'), findsNothing);
  });

  testWidgets('o Claude não respondeu: diz por quê e nada se perde', (
    tester,
  ) async {
    repository.refuse = 'O Claude não respondeu: conta deslogada';
    final results = await open(tester);
    await tester.enterText(byKey('duo-form-name'), 'Egeon');
    await tester.pump();
    await next(tester);
    await tester.tap(byKey('duo-scope-p1'));
    await tester.pump();
    await next(tester);
    await tester.tap(byKey('duo-form-next'));
    await settleDuo(tester);
    expect(byKey('duo-form-error'), findsOneWidget);
    expect(find.textContaining('conta deslogada'), findsOneWidget);
    expect(find.text('Criar Egeon'), findsOneWidget);
    expect(results, isEmpty);
  });

  testWidgets('ajustar guarda no mesmo Duo', (tester) async {
    await open(tester, duo: duoWith());
    expect(find.text('Configurar Egeon'), findsOneWidget);
    await tester.enterText(byKey('duo-form-name'), 'Egeonzinho');
    await tester.pump();
    await tester.tap(byKey('duo-form-save'));
    await settleDuo(tester);
    expect(repository.calls, ['update egeon']);
    expect(repository.profile!.name, 'Egeonzinho');
    expect(repository.profile!.projects, ['p1']);
  });

  testWidgets('apagar pergunta antes', (tester) async {
    await open(tester, duo: duoWith());
    await tester.ensureVisible(byKey('duo-form-dismiss'));
    await settleDuo(tester);
    await tester.tap(byKey('duo-form-dismiss'));
    await settleDuo(tester);
    expect(repository.calls, isEmpty);
    await tester.tap(find.text('Apagar').last);
    await settleDuo(tester);
    expect(repository.calls, ['dismiss egeon']);
  });
}
