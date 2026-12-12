import 'package:egeon_deck/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_deck/commons/widgets/eg/tooltip.dart' as eg;
import 'package:egeon_deck/features/node/agent/domain/entities/acp_status.dart';
import 'package:egeon_deck/features/node/agent/domain/entities/agent_status.dart';
import 'package:egeon_deck/features/node/agent/domain/entities/effort_dial_view.dart';
import 'package:egeon_deck/features/node/agent/presentation/widgets/agent_accessory.dart';
import 'package:egeon_deck/features/node/agent/domain/errors/agent_error.dart';
import 'package:egeon_deck/features/node/agent/presentation/widgets/acp_body.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_update.dart';
import 'package:egeon_deck/features/chat/domain/entities/permission_request.dart';

import '../../../support/chat_fixtures.dart';
import '../../../support/eg_host.dart';
import '../../../support/fake_chat_repository.dart';
import '../../../support/fake_agent_repository.dart';
import '../../../support/inject_fakes.dart';

Future<FakeAgentRepository> pumpBody(
  WidgetTester tester,
  AcpStatus status, {
  FakeChatRepository? chat,
  Object? failure,
}) async {
  final repo = FakeAgentRepository()..commandFailure = failure;
  injectFakes(agent: (_) => repo, chat: chat);
  await tester.pumpWidget(
    egHost(
      size: const Size(600, 400),
      SizedBox(
        width: 600,
        height: 400,
        child: AcpBody(workbenchId: 'b', nodeId: 'agy', status: status),
      ),
    ),
  );
  await tester.pump();
  return repo;
}

void main() {
  hintTests();
  test('o card lê transport e acp do nó', () {
    final card = CanvasCard.fromNode({
      'id': 'agy',
      'type': 'agent',
      'transport': 'acp',
      'acp': {
        'state': 'login',
        'detail': 'entre',
        'methods': [
          {'id': 'oauth-personal', 'name': 'Log in with Google'},
        ],
      },
    });
    expect(card.isAcp, isTrue);
    expect(card.acp!.phase, AcpPhase.login);
    expect(card.acp!.methods.single.id, 'oauth-personal');
    final pty = CanvasCard.fromNode({'id': 'c', 'type': 'agent'});
    expect(pty.isAcp, isFalse);
  });

  testWidgets('login: um botão por método chama node_login', (tester) async {
    final repo = await pumpBody(
      tester,
      const AcpStatus(
        phase: AcpPhase.login,
        detail: 'Entre para continuar',
        methods: [
          AcpLoginMethod(id: 'oauth-personal', name: 'Log in with Google'),
          AcpLoginMethod(id: 'gemini-api-key', name: 'Chave de API'),
        ],
      ),
    );
    expect(find.text('Entre para continuar'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('acp-login-gemini-api-key')));
    await tester.pump();
    expect(repo.logins, ['gemini-api-key']);
  });

  testWidgets('subindo mostra o aviso, sem conversa', (tester) async {
    await pumpBody(tester, const AcpStatus());
    expect(find.byKey(const ValueKey('acp-starting')), findsOneWidget);
  });

  testWidgets('saiu mostra o motivo do core', (tester) async {
    await pumpBody(
      tester,
      const AcpStatus(phase: AcpPhase.exited, detail: 'agy caiu'),
    );
    expect(find.text('agy caiu'), findsOneWidget);
  });

  testWidgets('pronto: a conversa, a bandeja sem Sempre e o botão parar', (
    tester,
  ) async {
    final chat = FakeChatRepository();
    final repo = await pumpBody(
      tester,
      const AcpStatus(phase: AcpPhase.ready),
      chat: chat,
    );
    chat.reset(
      1,
      const [],
      participants: const [
        ChatParticipantInfo(
          id: 'agy',
          address: 'b/agy',
          isAgent: true,
          activity: 'working',
        ),
      ],
      permissions: [
        PermissionRequest.fromMap({
          'id': 'p1',
          'tool': 'run_command',
          'summary': 'git status',
          'always': false,
          'address': 'b/agy',
        }),
      ],
    );
    await tester.pump();
    await tester.pump();
    // O composer do card abriu a sala antes de os participantes chegarem: a
    // mensagem sai privada, e é ela que a thread do card mostra.
    await tester.enterText(find.byType(EditableText).first, 'oi');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(chat.privateSends, ['oi']);
    expect(find.byKey(const ValueKey('permission-tray')), findsOneWidget);
    expect(find.text('Permitir'), findsOneWidget);
    expect(find.byKey(const ValueKey('permission-always')), findsNothing);
    expect(find.textContaining('rodar'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('acp-stop')));
    await tester.pump();
    expect(repo.cancelled, 1);
  });

  testWidgets('a conversa é a do tópico do nó, com o pedido de outro agente', (
    tester,
  ) async {
    final chat = FakeChatRepository();
    await pumpBody(tester, const AcpStatus(phase: AcpPhase.ready), chat: chat);
    expect(chat.nodesWatched, ['agy']);
    // O filtro da Geral não traz o que o maestro pediu ao agy: só o tópico do
    // nó traz, e é ele que a tela mostra.
    chat.reset(1, [prompt(9)]);
    chat.pushNode(
      'agy',
      ChatUpdate(
        workbench: 'b',
        rev: 1,
        ops: [
          ResetOp([
            ChatBlock.fromMap({
              ...prompt(1).raw,
              'from': 'b/maestro',
              'text': 'pedido do maestro',
            }),
            header(1),
            prose(1),
          ]),
        ],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('pedido do maestro'), findsOneWidget);
    expect(
      find.textContaining('[ED] mensagem de', findRichText: true),
      findsOneWidget,
    );
    expect(find.textContaining('maestro', findRichText: true), findsWidgets);
    expect(find.textContaining('Resposta 1'), findsOneWidget);
    expect(find.textContaining('pergunta 9'), findsNothing);
  });

  const loginStatus = AcpStatus(
    phase: AcpPhase.login,
    methods: [AcpLoginMethod(id: 'm', name: 'Entrar')],
  );

  testWidgets('login recusado mostra o texto do core', (tester) async {
    await pumpBody(
      tester,
      loginStatus,
      failure: const AgentRefused('sem rede'),
    );
    await tester.tap(find.byKey(const ValueKey('acp-login-m')));
    await tester.pump();
    await tester.pump();
    expect(find.text('sem rede'), findsOneWidget);
  });

  testWidgets('login com o core fora do ar não mostra texto inventado', (
    tester,
  ) async {
    await pumpBody(tester, loginStatus, failure: const AgentOffline());
    await tester.tap(find.byKey(const ValueKey('acp-login-m')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Instance of'), findsNothing);
    expect(find.byKey(const ValueKey('acp-login-m')), findsOneWidget);
  });
}

void hintTests() {
  testWidgets('dica do core (nó ACP) vale no lugar do "reinicia"', (
    tester,
  ) async {
    final repo = FakeAgentRepository(
      status: const AgentStatus(
        modelTitle: 'Gemini 4 Neon',
        offersModel: true,
        modelHint: 'Modelo em uso: Gemini 4 Neon — vale já, na mesma conversa',
        offersEffort: true,
        effortHint: 'Esforço — vale já, na mesma conversa',
        dial: EffortDialView(
          levels: ['low', 'high'],
          markIndex: 0,
          label: 'low',
        ),
      ),
    );
    injectFakes(agent: (_) => repo);
    await tester.pumpWidget(
      egHost(
        size: const Size(900, 200),
        const SizedBox(
          width: 800,
          height: 36,
          child: AgentAccessory(workbenchId: 'b', nodeId: 'agy'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is eg.Tooltip && w.message.contains('vale já, na mesma'),
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is eg.Tooltip &&
            w.message == 'Esforço — vale já, na mesma conversa',
      ),
      findsOneWidget,
    );
  });

  testWidgets('sem effort_hint, o esforço diz que reinicia (Claude)', (
    tester,
  ) async {
    final repo = FakeAgentRepository(
      status: const AgentStatus(
        modelTitle: 'Opus 5.5',
        offersModel: true,
        modelHint:
            'Modelo em uso: Opus 5.5 — escolher outro reinicia o terminal',
        dial: EffortDialView(
          levels: ['low', 'high'],
          markIndex: 0,
          label: 'low',
        ),
      ),
    );
    injectFakes(agent: (_) => repo);
    await tester.pumpWidget(
      egHost(
        size: const Size(900, 200),
        const SizedBox(
          width: 800,
          height: 36,
          child: AgentAccessory(workbenchId: 'b', nodeId: 'c'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.byWidgetPredicate(
        (w) => w is eg.Tooltip && w.message.contains('reinicia o terminal'),
      ),
      findsWidgets,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is eg.Tooltip && w.message.contains('vale já'),
      ),
      findsNothing,
    );
  });
}
