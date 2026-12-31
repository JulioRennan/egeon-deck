import 'package:egeon_deck/core/domain/entities/activity_summary.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_menu_section.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/pump_duo.dart';

void main() {
  late FakeDuoRepository repository;
  late List<String> opened;
  setUp(() {
    opened = [];
    repository = FakeDuoRepository(
      duos: [
        duoWith(
          doing: DuoDoing.following,
          about: 'chat',
          jobs: [
            jobWith('chat', title: 'Chat rápido', workbench: 'b1'),
            jobWith('abrindo', state: DuoJobState.opening),
            jobWith('fila', state: DuoJobState.asking, workbench: 'b2'),
            jobWith('menu', state: DuoJobState.ready, workbench: 'b3'),
            jobWith('velha', state: DuoJobState.merged, workbench: 'b4'),
            jobWith('espera', state: DuoJobState.queued),
          ],
        ),
      ],
      organization: duoOrganization([
        duoBench('b1', 'chat-rapido', active: true),
        duoBench('b2', 'fila-nova'),
        duoBench('b3', 'menu-novo'),
        duoBench('b4', 'velha'),
      ]),
    );
  });

  Widget section() => DuoMenuSection(
    onOpen: (duo, {job}) => opened.add('duo $duo ${job ?? ''}'.trim()),
    onBench: (bench) => opened.add('bancada $bench'),
    onCreate: () => opened.add('criar'),
    onAll: () => opened.add('todos'),
  );

  testWidgets('sem Duo, o ovo convida a criar', (tester) async {
    await pumpDuo(tester, FakeDuoRepository(), section());
    expect(find.text('Criar um Duo'), findsOneWidget);
    expectHandOnEveryClickable(tester);
    await tester.tap(byKey('menu-duo-create'));
    expect(opened, ['criar']);
  });

  testWidgets('as bancadas dele, a que espera você primeiro', (tester) async {
    await pumpDuo(tester, repository, section());
    expect(find.text('Criar um Duo'), findsNothing);
    final rows = [
      for (final id in ['fila', 'menu', 'chat', 'abrindo'])
        tester.getTopLeft(byKey('menu-duo-job-$id')).dy,
    ];
    expect(rows, orderedEquals([...rows]..sort()));
    expect(byKey('menu-duo-job-velha'), findsNothing);
    expect(find.text('espera você'), findsOneWidget);
    expect(find.text('pronta'), findsOneWidget);
    expect(find.text('1 na fila'), findsOneWidget);
    expectHandOnEveryClickable(tester);
  });

  testWidgets('a bancada abre a bancada; sem ela, abre a tarefa', (
    tester,
  ) async {
    await pumpDuo(tester, repository, section());
    await tester.tap(byKey('menu-duo-job-chat'));
    await tester.tap(byKey('menu-duo-job-abrindo'));
    await tester.tap(find.text('Egeon'));
    expect(opened, ['bancada b1', 'duo egeon abrindo', 'duo egeon']);
  });

  testWidgets('com um Duo, ainda dá para criar outro e ver todos', (
    tester,
  ) async {
    await pumpDuo(tester, repository, section());
    await tester.tap(byKey('menu-duo-all'));
    await tester.tap(find.bySemanticsLabel('Criar um Duo'));
    expect(opened, ['todos', 'criar']);
  });

  testWidgets('fecha e abre a lista de bancadas', (tester) async {
    await pumpDuo(tester, repository, section());
    await tester.tap(byKey('menu-duo-toggle-egeon'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(byKey('menu-duo-job-chat'), findsNothing);
    await tester.tap(byKey('menu-duo-toggle-egeon'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(byKey('menu-duo-job-chat'), findsOneWidget);
  });

  testWidgets('o terminal parado da bancada dele não chama você', (
    tester,
  ) async {
    // Quem responde ao maestro é o Duo: só a tarefa dele que espera conta.
    repository
      ..duos = [
        duoWith(jobs: [jobWith('chat', workbench: 'b1')]),
      ]
      ..organization = duoOrganization([
        duoBench(
          'b1',
          'chat-rapido',
          activity: const ActivitySummary(attention: 2),
        ),
      ]);
    await pumpDuo(tester, repository, section());
    expect(find.text('espera você'), findsNothing);
    expect(find.text('2'), findsNothing);
  });
}
