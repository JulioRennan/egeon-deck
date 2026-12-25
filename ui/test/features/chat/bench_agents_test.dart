import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/bench_agents.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/node_conversation.dart';
import 'package:egeon_deck/theme/egeon_editor.dart';
import 'package:egeon_deck/theme/egeon_tokens.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import '../../support/eg_host.dart';
import '../../support/fake_chat_repository.dart';
import '../../support/inject_fakes.dart';

const _asker = ChatParticipantInfo(
  id: 'codex',
  address: 'deck/codex',
  isAgent: true,
  activity: 'asking',
  status: 'precisa de você',
  needsAttention: true,
);

const _ask = PermissionRequest(
  id: 'p1',
  tool: 'Bash',
  summary: 'npm test',
  canAlwaysAllow: true,
  agent: 'codex',
  address: 'deck/codex',
);

Future<FakeChatRepository> _mount(
  WidgetTester tester, {
  List<ChatParticipantInfo> participants = const [
    backInfo,
    shellInfo,
    frontInfo,
    _asker,
  ],
  List<PermissionRequest> permissions = const [],
  bool quiet = false,
}) async {
  tester.view.physicalSize = const Size(1200, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final chat = FakeChatRepository();
  injectFakes(chat: chat);
  await tester.pumpWidget(
    egHost(
      size: const Size(1200, 800),
      fill: true,
      BenchAgents(
        workbenchId: 'b1',
        quiet: quiet,
        face: (node, size) => SizedBox.square(dimension: size),
        child: const Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            key: ValueKey('editor'),
            width: EgeonEditorSize.sidebarFull,
            child: AgentsStrip(),
          ),
        ),
      ),
    ),
  );
  chat.reset(1, const [], participants: participants, permissions: permissions);
  await tester.pump();
  await tester.pump();
  return chat;
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

Finder _head(String id) => find.byKey(ValueKey('head-$id'));

void main() {
  testWidgets('quem espera na frente, depois quem trabalha, e só agentes', (
    tester,
  ) async {
    await _mount(tester);
    double x(String id) => tester.getCenter(_head(id)).dx;
    expect(x('codex'), lessThan(x('front')));
    expect(x('front'), lessThan(x('back')));
    expect(_head('sh1'), findsNothing);
    expect(
      find.descendant(of: _head('back'), matching: find.byType(Opacity)),
      findsNothing,
      reason: 'parado não fica apagado',
    );
    await _unmount(tester);
  });

  testWidgets('o clique na linha a abre em grade, com nome e estado', (
    tester,
  ) async {
    await _mount(tester);
    final toggle = find.byKey(const ValueKey('agents-toggle'));
    // No canto da seta: no meio da linha pode haver uma cabecinha.
    Future<void> press() async {
      await tester.tapAt(tester.getTopRight(toggle) + const Offset(-10, 10));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(find.byKey(const ValueKey('agents-grid')), findsNothing);
    expect(find.text('front'), findsNothing);
    await press();
    expect(find.byKey(const ValueKey('agents-grid')), findsOneWidget);
    expect(find.byType(NodeConversation), findsNothing);
    for (final id in ['codex', 'front', 'back']) {
      expect(find.text(id), findsOneWidget);
    }
    expect(find.text('trabalhando…'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(_head('front'));
    await tester.pump();
    expect(find.byType(NodeConversation), findsOneWidget);

    await press();
    expect(find.byKey(const ValueKey('agents-grid')), findsNothing);
    await _unmount(tester);
  });

  testWidgets('com agentes demais, a linha diz quantos faltam', (tester) async {
    await _mount(
      tester,
      participants: [
        for (var i = 0; i < 9; i++)
          ChatParticipantInfo(id: 'a$i', address: 'deck/a$i', isAgent: true),
      ],
    );
    final heads = [
      for (var i = 0; i < 9; i++)
        if (_head('a$i').evaluate().isNotEmpty) i,
    ].length;
    expect(heads, inInclusiveRange(1, 8));
    expect(find.text('+${9 - heads}'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('agents-more')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_head('a8'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('de dentro do editor, a marca abre o mini chat e não o fecha', (
    tester,
  ) async {
    await _mount(tester);
    for (var i = 0; i < 2; i++) {
      BenchAgents.open(
        tester.element(find.byKey(const ValueKey('editor'))),
        'front',
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('mini-chat-front')), findsOneWidget);
    }
    await _unmount(tester);
  });

  testWidgets('bancada sem agente não tem a linha', (tester) async {
    await _mount(tester, participants: const [shellInfo]);
    expect(find.byKey(const ValueKey('agents-toggle')), findsNothing);
    await _unmount(tester);
  });

  testWidgets('o clique abre o mini chat; outro troca; de novo ou Esc fecha', (
    tester,
  ) async {
    final chat = await _mount(tester);
    await tester.tap(_head('front'));
    await tester.pump();
    expect(
      tester.widget<NodeConversation>(find.byType(NodeConversation)).nodeId,
      'front',
    );
    expect(chat.nodesWatched, contains('front'));
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('mini-chat-front'))).dx,
      EgeonEditorSize.rail + EgeonEditorSize.sidebarFull + EgeonSpace.s2,
      reason: 'ao lado da lateral',
    );

    await tester.tap(_head('back'));
    await tester.pump();
    expect(
      tester.widget<NodeConversation>(find.byType(NodeConversation)).nodeId,
      'back',
    );

    await tester.tap(_head('back'));
    await tester.pump();
    expect(find.byType(NodeConversation), findsNothing);

    await tester.tap(_head('front'));
    await tester.pump();
    await tester.tap(find.byType(EditableText).first);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(find.byType(NodeConversation), findsNothing);
    await _unmount(tester);
  });

  testWidgets('o pedido aparece sozinho, um por vez, e responde dali', (
    tester,
  ) async {
    final chat = await _mount(
      tester,
      permissions: const [
        _ask,
        PermissionRequest(id: 'p2', tool: 'Read', agent: 'front'),
      ],
    );
    expect(
      find.byKey(const ValueKey('bench-agents-permission')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('permission-p1')), findsOneWidget);
    expect(find.byKey(const ValueKey('permission-p2')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('permission-allow')));
    await tester.pump();
    expect(chat.answers.single, containsPair('answer', 'allow'));
    await _unmount(tester);
  });

  testWidgets('com o mini chat de quem pediu aberto, o pedido fica nele', (
    tester,
  ) async {
    final chat = await _mount(tester, permissions: const [_ask]);
    await tester.tap(_head('codex'));
    await tester.pump();
    // O core reenvia o estado a cada assinatura; o falso, só quando se pede.
    chat.reset(
      2,
      const [],
      participants: const [frontInfo, _asker],
      permissions: const [_ask],
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.descendant(
        of: find.byType(NodeConversation),
        matching: find.byKey(const ValueKey('permission-p1')),
      ),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('bench-agents-permission')), findsNothing);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('com o chat da bancada à vista, o pedido não se repete', (
    tester,
  ) async {
    await _mount(tester, permissions: const [_ask], quiet: true);
    expect(find.byKey(const ValueKey('bench-agents-permission')), findsNothing);
    await _unmount(tester);
  });
}
