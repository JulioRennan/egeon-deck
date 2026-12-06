import 'package:egeon_deck/commons/widgets/eg/tooltip.dart' as eg;
import 'package:egeon_deck/features/node/agent/domain/entities/agent_status.dart';
import 'package:egeon_deck/features/node/agent/domain/entities/model_choice.dart';
import 'package:egeon_deck/features/node/agent/presentation/widgets/agent_accessory.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/eg_host.dart';
import '../../../support/fake_agent_repository.dart';
import '../../../support/inject_fakes.dart';

const _modes = [
  ModeEntry(
    value: 'default',
    label: 'Default',
    description: 'Ask before edits and commands.',
    selected: true,
  ),
  ModeEntry(
    value: 'accept-edits',
    label: 'Accept edits',
    description: 'Edit files without asking.',
  ),
  ModeEntry(value: 'plan', label: 'Plan', description: 'Plan, do not edit.'),
];

Future<FakeAgentRepository> _pump(
  WidgetTester tester,
  AgentStatus status,
) async {
  tester.view
    ..physicalSize = const Size(2000, 800)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeAgentRepository(status: status);
  injectFakes(agent: (_) => repo);
  await tester.pumpWidget(
    egHost(
      size: const Size(2000, 800),
      const SizedBox(
        width: 1900,
        height: 36,
        child: AgentAccessory(workbenchId: 'b', nodeId: 'agy'),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return repo;
}

void main() {
  testWidgets('sem modos, o card não tem seletor de modo (Claude)', (
    tester,
  ) async {
    await _pump(tester, FakeAgentRepository.sample);
    expect(find.byKey(const ValueKey('mode-picker')), findsNothing);
  });

  testWidgets(
    'o seletor mostra o modo em uso, a dica do core e as descrições',
    (tester) async {
      final repo = await _pump(
        tester,
        const AgentStatus(
          modelTitle: 'Gemini 4 Neon',
          offersModel: true,
          modes: _modes,
          modeHint: 'Modo em uso: Default — escolher outro vale já',
        ),
      );
      expect(find.text('modo'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const ValueKey('mode-label'))).data,
        'Default',
      );
      expect(
        find.byWidgetPredicate(
          (w) =>
              w is eg.Tooltip &&
              w.message == 'Modo em uso: Default — escolher outro vale já',
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('mode-picker')));
      await tester.pump(const Duration(milliseconds: 300));
      // A descrição do agente é a dica de cada linha, longa demais para ela.
      for (final tip in [
        'Ask before edits and commands.',
        'Plan, do not edit.',
      ]) {
        expect(
          find.byWidgetPredicate((w) => w is eg.Tooltip && w.message == tip),
          findsOneWidget,
        );
      }
      await tester.tap(find.text('Plan'));
      await tester.pump();
      expect((repo.choices.single as ModePick).mode, 'plan');
    },
  );

  testWidgets('o modo muda sozinho: o selected novo aparece', (tester) async {
    final repo = await _pump(
      tester,
      const AgentStatus(offersModel: true, modes: _modes),
    );
    repo.push(
      const AgentStatus(
        offersModel: true,
        modes: [
          ModeEntry(value: 'default', label: 'Default'),
          ModeEntry(value: 'plan', label: 'Plan', selected: true),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('mode-label'))).data,
      'Plan',
    );
  });
}
