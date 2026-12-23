import 'package:egeon_deck/features/node/agent/presentation/widgets/agent_facts.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_agent_repository.dart';
import '../../../support/inject_fakes.dart';
import '../../../support/overlay_host.dart';

void main() {
  testWidgets('a ficha diz o modelo com o esforço e quanto do contexto', (
    tester,
  ) async {
    injectFakes(agent: (_) => FakeAgentRepository());
    await tester.pumpWidget(
      overlayHost(
        const Center(
          child: SizedBox(
            width: 288,
            child: AgentFacts(workbenchId: 'b1', nodeId: 'back'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('Opus 5.5 · médio'), findsOneWidget);
    expect(find.text('18%'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
