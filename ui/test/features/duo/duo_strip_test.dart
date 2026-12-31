import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_bench_face.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_face.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_strip.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';
import '../../support/fake_duo_repository.dart';
import '../../support/pump_duo.dart';

void main() {
  late FakeDuoRepository repository;
  late List<String> seen;
  setUp(() {
    seen = [];
    repository = FakeDuoRepository();
  });

  Future<void> pump(WidgetTester tester, DuoJobState state) {
    repository.duos = [
      duoWith(
        jobs: [jobWith('chat', title: 'Chat', state: state, workbench: 'b1')],
      ),
    ];
    return pumpDuo(
      tester,
      repository,
      fill: false,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DuoStrip(workbench: 'b1', onJob: (duo, job) => seen.add('$duo/$job')),
          const DuoStrip(workbench: 'minha', onJob: _never),
          const DuoBenchFace('b1'),
          const DuoBenchFace('minha'),
        ],
      ),
    );
  }

  testWidgets('diz quem está tocando e deixa assumir', (tester) async {
    await pump(tester, DuoJobState.working);
    expect(
      find.textContaining('Egeon está tocando', findRichText: true),
      findsOneWidget,
      reason: 'a sua bancada não tem faixa',
    );
    expect(find.byType(DuoFace), findsNWidgets(2), reason: 'faixa e nome');
    await tester.tap(byKey('duo-strip-job'));
    expect(seen, ['egeon/chat']);
    await tester.tap(byKey('duo-strip-take'));
    expect(repository.calls, ['takeOver egeon/chat']);
  });

  testWidgets('com você, devolve ou manda conferir', (tester) async {
    await pump(tester, DuoJobState.withYou);
    expect(
      find.textContaining('Você está tocando', findRichText: true),
      findsOneWidget,
    );
    expect(byKey('duo-strip-take'), findsNothing);
    await tester.tap(byKey('duo-strip-back'));
    await tester.tap(byKey('duo-strip-done'));
    expect(repository.calls, [
      'handBack egeon/chat',
      'handBackDone egeon/chat',
    ]);
  });

  testWidgets('pronta, não há o que assumir', (tester) async {
    await pump(tester, DuoJobState.ready);
    expect(byKey('duo-strip-take'), findsNothing);
    expect(byKey('duo-strip-job'), findsOneWidget);
  });
}

void _never(String duo, String job) => fail('a sua bancada não tem faixa');
