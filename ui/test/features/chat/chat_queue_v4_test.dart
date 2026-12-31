import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/commons/widgets/eg/icon_button.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_completion.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_queue.dart';
import 'package:egeon_deck/features/chat/presentation/page/chat_page.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_header.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/queue_bits.dart';
import 'package:egeon_deck/features/node/agent/presentation/widgets/agent_traits.dart';
import 'package:egeon_deck/features/node/queue/domain/entities/prompt_queue.dart';
import 'package:egeon_deck/features/node/queue/domain/entities/queue_item.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fake_agent_repository.dart';
import '../../support/fake_chat_repository.dart';
import '../../support/fake_terminal_repository.dart';
import '../../support/in_memory_queue_repository.dart';
import '../../support/inject_fakes.dart';
import '../../support/overlay_host.dart';

import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';

const size = Size(1300, 800);

PromptQueue sampleQueue({bool auto = true}) => PromptQueue(
  auto: auto,
  targets: const [QueueTarget(id: 'front', label: 'front')],
  items: [
    QueueItem(
      id: 'd1',
      text: 'rodar os testes',
      status: ItemStatus.done,
      sentTo: 'front',
      sentAt: DateTime.now().subtract(const Duration(hours: 1)),
    ),
    QueueItem(
      id: 's1',
      text: 'revisar o PR',
      status: ItemStatus.sent,
      sentTo: 'front',
      sentAt: DateTime.now().subtract(const Duration(minutes: 3)),
    ),
    const QueueItem(id: 'a1', text: 'trocar o ícone'),
    const QueueItem(id: 'b1', text: 'subir a versão'),
  ],
);

class Harness {
  Harness(this.chat, this.queue, this.agent);

  final FakeChatRepository chat;
  final InMemoryQueueRepository queue;
  final FakeAgentRepository agent;
  final edited = <String>[];
  var canvas = 0;
}

Future<Harness> mount(
  WidgetTester tester, {
  PromptQueue? queue,
  bool withQueue = true,
  Size size = size,
  ChatSkills? skills,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final h = Harness(
    FakeChatRepository(),
    InMemoryQueueRepository(queue: queue ?? sampleQueue()),
    FakeAgentRepository(),
  );
  injectFakes(
    chat: h.chat,
    terminals: FakeTerminalRepository(),
    agent: (_) => h.agent,
    queue: (_) => h.queue,
  );
  await tester.pumpWidget(
    overlayHost(
      ChatPage(
        workbenchId: 'b1',
        traitsFor: (id) => AgentTraits(workbenchId: 'b1', nodeId: id),
        onEditAgent: h.edited.add,
        onShowCanvas: () => h.canvas++,
        skills: skills,
      ),
      size: size,
    ),
  );
  h.chat.reset(
    1,
    conversation(1),
    participants: const [frontInfo, backInfo],
    queues: [
      if (withQueue) const ChatQueueInfo(id: 'fila', summary: '2 pendentes'),
    ],
  );
  await settle(tester);
  return h;
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump();
  }
}

Finder composerText(String text) => find.descendant(
  of: find.byKey(const ValueKey('composer-field')),
  matching: find.text(text),
);

Future<void> typeAndEnter(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(EditableText), text);
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await settle(tester);
}

void main() {
  setUp(() => promptQueues = true);
  tearDown(() => promptQueues = false);
  // O privado está guardado na tela (decisão 68); os testes dele seguem.
  setUp(() => privateRooms = true);
  tearDown(() => privateRooms = false);
  test('o "há quanto tempo" é curto', () {
    final now = DateTime(2026, 12, 2, 12);
    expect(sinceLabel(now.subtract(const Duration(seconds: 40)), now), '40 s');
    expect(
      sinceLabel(now.subtract(const Duration(minutes: 12)), now),
      '12 min',
    );
    expect(sinceLabel(now.subtract(const Duration(hours: 2)), now), '2 h');
  });

  testWidgets('guardada, some do chat mesmo com itens (decisão 141)', (
    tester,
  ) async {
    promptQueues = false;
    await mount(tester);
    for (final key in ['queue-strip', 'chat-queue-toggle', 'composer-mode']) {
      expect(find.byKey(ValueKey(key)), findsNothing);
    }
  });

  group('faixa da fila', () {
    testWidgets('mostra quantos, o próximo e o destino; some sem nada', (
      tester,
    ) async {
      await mount(tester);
      expect(find.text('2 na fila'), findsOneWidget);
      expect(find.byKey(const ValueKey('queue-strip-next')), findsOneWidget);
      expect(find.text('trocar o ícone'), findsOneWidget);
      expect(find.byKey(const ValueKey('queue-strip-paused')), findsNothing);
    });

    testWidgets('sem fila na bancada, a faixa não aparece', (tester) async {
      await mount(tester, withQueue: false);
      expect(find.byKey(const ValueKey('queue-strip')), findsNothing);
    });

    testWidgets('pausada diz; abrir lista o que roda e as ações agem', (
      tester,
    ) async {
      final h = await mount(tester, queue: sampleQueue(auto: false));
      expect(find.byKey(const ValueKey('queue-strip-paused')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('queue-strip')));
      await settle(tester);
      expect(find.byKey(const ValueKey('queue-strip-now')), findsOneWidget);
      expect(find.textContaining('front rodando há 3 min'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('queue-raise-b1')));
      await settle(tester);
      expect(h.queue.queue.items.map((i) => i.id), [
        'd1',
        's1',
        'b1',
        'a1',
      ], reason: 'subir passa à frente do pendente anterior');

      await tester.tap(find.byKey(const ValueKey('queue-remove-a1')));
      await settle(tester);
      expect(h.queue.queue.indexOf('a1'), isNull);

      await tester.tap(find.byKey(const ValueKey('queue-strip-pause')));
      await settle(tester);
      expect(h.queue.queue.auto, isTrue, reason: 'Retomar liga o automático');
    });

    testWidgets('enviar agora manda o item ao destino', (tester) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('queue-strip')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('queue-send-b1')));
      await settle(tester);
      final item = h.queue.queue.items.firstWhere((i) => i.id == 'b1');
      expect(item.status, ItemStatus.sent);
      expect(item.sentTo, 'front');
    });
  });

  group('painel da fila', () {
    testWidgets('o botão da fila abre Agora, Próximos e Feitos, e fecha', (
      tester,
    ) async {
      await mount(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('chat-queue-toggle')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('chat-queue-panel')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('chat-queue-toggle')));
      await settle(tester);
      expect(find.byKey(const ValueKey('chat-queue-panel')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('chat-queue-panel')),
          matching: find.text('Agora'),
        ),
        findsOneWidget,
      );
      expect(find.text('Próximos'), findsOneWidget);
      expect(find.text('Feitos'), findsOneWidget);
      expect(find.byKey(const ValueKey('queue-panel-now')), findsOneWidget);
      expect(find.byKey(const ValueKey('queue-panel-done-d1')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('queue-done-toggle')));
      await settle(tester);
      expect(find.byKey(const ValueKey('queue-panel-done-d1')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('queue-panel-close')));
      await settle(tester);
      expect(find.byKey(const ValueKey('chat-queue-panel')), findsNothing);
    });

    testWidgets('em janela estreita o painel cobre a conversa sem espremer', (
      tester,
    ) async {
      await mount(tester, size: const Size(800, 600));
      await tester.tap(find.byKey(const ValueKey('chat-queue-toggle')));
      await settle(tester);
      expect(find.byKey(const ValueKey('chat-queue-panel')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('pausar, mandar de novo e ver a resposta', (tester) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('chat-queue-toggle')));
      await settle(tester);

      await tester.tap(find.byKey(const ValueKey('queue-panel-pause')));
      await settle(tester);
      expect(h.queue.queue.auto, isFalse);
      expect(find.text('Retomar'), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('queue-resend-d1')));
      await settle(tester);
      final pending = [
        for (final i in h.queue.queue.items)
          if (i.status == ItemStatus.pending) i.text,
      ];
      expect(pending.first, 'rodar os testes', reason: 'entra como o próximo');

      privateRooms = false;
      await tester.tap(find.byKey(const ValueKey('queue-view-d1')));
      await settle(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('chat-only')),
          matching: find.textContaining('front', findRichText: true),
        ),
        findsWidgets,
        reason: 'ver a resposta deixa só a conversa com quem respondeu',
      );
    });
  });

  group('modo Fila do composer', () {
    testWidgets('em Fila, enviar põe no fim da fila e não manda', (
      tester,
    ) async {
      final h = await mount(tester);
      expect(
        find.byKey(const ValueKey('composer-send-SendNow')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('composer-mode')));
      await settle(tester);
      await tester.tap(find.text('Pôr na fila').last);
      await settle(tester);
      expect(
        find.byKey(const ValueKey('composer-send-SendToQueue')),
        findsOneWidget,
      );
      await typeAndEnter(tester, 'atualizar o changelog');
      expect(h.chat.sent, isEmpty);
      expect(h.queue.queue.items.last.text, 'atualizar o changelog');

      await tester.tap(find.byKey(const ValueKey('composer-mode')));
      await settle(tester);
      await tester.tap(find.text('Enviar agora'));
      await settle(tester);
      await typeAndEnter(tester, 'oi');
      expect(h.chat.sent.single.text, 'oi');
    });

    testWidgets('sem fila na bancada, a primeira entrada cria uma andando', (
      tester,
    ) async {
      final h = await mount(
        tester,
        queue: const PromptQueue(),
        withQueue: false,
      );
      await tester.tap(find.byKey(const ValueKey('composer-mode')));
      await settle(tester);
      await tester.tap(find.text('Pôr na fila').last);
      await settle(tester);
      await typeAndEnter(tester, 'primeira tarefa');
      expect(h.chat.newQueues, ['front'], reason: 'ligada ao agente em foco');
      expect(h.queue.queue.items.single.text, 'primeira tarefa');
      expect(h.queue.queue.auto, isTrue);
    });
  });

  group('editar um item', () {
    testWidgets('carrega no composer com a barra; ↵ salva no item', (
      tester,
    ) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('queue-strip')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('queue-edit-b1')));
      await settle(tester);
      expect(find.byKey(const ValueKey('queue-edit-bar')), findsOneWidget);
      expect(find.text('Editando item 2'), findsOneWidget);
      expect(composerText('subir a versão'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('composer-send-SendEditing')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('composer-mode')), findsNothing);

      await typeAndEnter(tester, 'subir a versão 2.0');
      expect(
        h.queue.queue.items.firstWhere((i) => i.id == 'b1').text,
        'subir a versão 2.0',
      );
      expect(h.chat.sent, isEmpty);
      expect(find.byKey(const ValueKey('queue-edit-bar')), findsNothing);
    });

    testWidgets('esc desiste e esvazia o composer', (tester) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('chat-queue-toggle')));
      await settle(tester);
      await tester.tap(find.text('trocar o ícone').last);
      await settle(tester);
      expect(find.text('editando no composer…'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.byKey(const ValueKey('queue-edit-bar')), findsNothing);
      expect(composerText('trocar o ícone'), findsNothing);
      expect(
        h.queue.queue.items.firstWhere((i) => i.id == 'a1').text,
        'trocar o ícone',
      );
    });

    testWidgets('ajustar e mandar de novo entra como o próximo', (
      tester,
    ) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('chat-queue-toggle')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('queue-edit-resend-d1')));
      await settle(tester);
      expect(find.textContaining('Mandando de novo'), findsOneWidget);
      await typeAndEnter(tester, 'rodar os testes de novo');
      final pending = [
        for (final i in h.queue.queue.items)
          if (i.status == ItemStatus.pending) i.text,
      ];
      expect(pending.first, 'rodar os testes de novo');
    });
  });

  group('composer v4', () {
    testWidgets(
      'com destino agente, o modelo, o esforço e a barra do contexto',
      (tester) async {
        await mount(tester);
        expect(find.byKey(const ValueKey('composer-traits')), findsOneWidget);
        expect(find.byKey(const ValueKey('model-picker')), findsOneWidget);
        expect(find.byKey(const ValueKey('effort-picker')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('context-chip')),
          findsOneWidget,
          reason: 'o contexto fica na ficha do agente',
        );
        expect(find.byKey(const ValueKey('ultracode')), findsNothing);
        expect(find.byKey(const ValueKey('agent-restart')), findsNothing);
      },
    );

    testWidgets('trocar o modelo pelo chip vai ao agente', (tester) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('model-picker')));
      await settle(tester);
      await tester.tap(find.text('Sonnet 5.5'));
      await settle(tester);
      expect(h.agent.choices, isNotEmpty);
    });

    testWidgets('"todos" manda a cada agente e tira o modelo e o esforço', (
      tester,
    ) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('composer-target')));
      await settle(tester);
      await tester.tap(find.text('Todos').last);
      await settle(tester);
      expect(find.byKey(const ValueKey('composer-traits')), findsNothing);
      await typeAndEnter(tester, 'bom dia');
      expect(h.chat.sent.single.to, ['front', 'back']);
    });

    testWidgets('⌘↵ põe esta na fila e o modo continua Agora', (tester) async {
      final h = await mount(tester);
      await tester.enterText(find.byType(EditableText), 'depois veja');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await settle(tester);
      expect(h.chat.sent, isEmpty);
      await typeAndEnter(tester, 'agora');
      expect(h.chat.sent.single.text, 'agora');
    }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

    testWidgets('o + reúne anexo, comandos e menção', (tester) async {
      await mount(tester);
      await tester.tap(
        find.byWidgetPredicate(
          (w) => w is IconButton && w.icon == EgIcons.plus,
        ),
      );
      await settle(tester);
      expect(find.text('Anexar arquivo'), findsOneWidget);
      await tester.tap(find.text('Mencionar agente'));
      await settle(tester);
      expect(composerText('@'), findsOneWidget);
    });
  });

  group('topo da conversa', () {
    testWidgets('os rostos: clicar fala com ele, de novo abre a ficha', (
      tester,
    ) async {
      final h = await mount(tester);
      await tester.tap(find.byKey(const ValueKey('chat-show-canvas')));
      expect(h.canvas, 1);

      await tester.tap(find.byKey(const ValueKey('chat-face-back')));
      await settle(tester);
      expect(find.byKey(const ValueKey('agent-sheet')), findsNothing);
      await typeAndEnter(tester, 'oi');
      expect(h.chat.sent.single.to, ['back']);

      await tester.tap(find.byKey(const ValueKey('chat-face-back')));
      await settle(tester);
      await tester.tap(find.text('Papel e regras'));
      await settle(tester);
      expect(h.edited, ['back']);
    });

    testWidgets('só a conversa com um agente, e o caminho de volta', (
      tester,
    ) async {
      await mount(tester);
      expect(find.text('pergunta 0'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('chat-face-back')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('chat-face-back')));
      await settle(tester);
      await tester.tap(find.text('Mostrar só a conversa com back'));
      await settle(tester);
      expect(find.text('pergunta 0'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('chat-only')));
      await settle(tester);
      expect(find.text('pergunta 0'), findsOneWidget);
    });

    testWidgets('o que não cabe vai ao +N; quem recebe fica à vista', (
      tester,
    ) async {
      final h = await mount(tester, size: const Size(560, 800));
      h.chat.reset(
        2,
        conversation(1),
        participants: [
          for (var i = 0; i < 9; i++)
            ChatParticipantInfo(id: 'a$i', address: 'deck/a$i', isAgent: true),
        ],
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('chat-face-a8')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('chat-face-rest')));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('chat-rest-a8')));
      await settle(tester);
      expect(find.byKey(const ValueKey('chat-face-a8')), findsOneWidget);
    });
  });

  test('o estado sem linha do core vira palavra', () {
    expect(
      ChatHeader.stateOf(
        const ChatParticipantInfo(
          id: 'x',
          address: 'd/x',
          isAgent: true,
          needsAttention: true,
        ),
      ),
      'Precisa de você',
    );
  });

  group('skills no chat (decisão 93)', () {
    final details = <String>[];
    final skills = ChatSkills(
      agentButton: (id, _) =>
          Text('skills de $id', key: ValueKey('skills-$id')),
      onBenchDetail: details.add,
    );

    testWidgets('na Geral não há botão de skills: elas ficam à esquerda', (
      tester,
    ) async {
      await mount(tester, skills: skills);
      expect(find.byKey(const ValueKey('skills-back')), findsNothing);
      expect(find.textContaining('skills de'), findsNothing);
    });

    testWidgets('no privado, o botão do agente', (tester) async {
      await mount(tester, skills: skills);
      await tester.tap(find.text('back').first);
      await settle(tester);
      expect(find.byKey(const ValueKey('skills-back')), findsOneWidget);
    });

    group('⇥ numa skill do menu / abre o SKILL.md sem sair do chat', () {
      final peeked = <String>[];
      final peeking = ChatSkills(
        agentButton: (id, peeks) => StreamBuilder<String>(
          stream: peeks,
          builder: (_, snap) => Text('peek ${snap.data ?? '-'}'),
        ),
        onBenchDetail: peeked.add,
      );

      Future<void> slash(WidgetTester tester, Harness h) async {
        h.chat.completer = (text, caret) => ChatCompletion(
          items: const [
            CompletionItem(
              label: 'revisao-de-pr',
              insert: '/revisao-de-pr ',
              kind: 'skill',
              detail: 'Revisa diffs',
            ),
            CompletionItem(
              label: 'retomar',
              insert: '/retomar ',
              kind: 'builtin',
            ),
          ],
          start: 0,
          end: caret,
        );
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        await tester.enterText(find.byType(EditableText), '/rev');
        await settle(tester);
      }

      String field(WidgetTester tester) => tester
          .widget<EditableText>(find.byType(EditableText))
          .controller
          .text;

      testWidgets('na Geral, pede o detalhe ao painel de skills', (
        tester,
      ) async {
        final h = await mount(tester, skills: peeking);
        await slash(tester, h);
        expect(
          find.byKey(const ValueKey('completion-skills-peek')),
          findsOneWidget,
        );
        expect(
          find.text('⇥ ver o SKILL.md', findRichText: true),
          findsOneWidget,
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await settle(tester);
        expect(peeked, ['revisao-de-pr']);
        expect(find.byKey(const ValueKey('completion-menu')), findsNothing);
        expect(field(tester), '/rev', reason: 'o ⇥ não completa');
      });

      testWidgets('no privado, manda a skill ao botão do agente', (
        tester,
      ) async {
        final h = await mount(tester, skills: peeking);
        await tester.tap(find.text('back').first);
        await settle(tester);
        expect(find.text('peek -'), findsOneWidget);
        await slash(tester, h);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await settle(tester);
        expect(find.text('peek revisao-de-pr'), findsOneWidget);
        expect(field(tester), '/rev');
      });

      testWidgets('num comando, o ⇥ completa como antes', (tester) async {
        peeked.clear();
        final h = await mount(tester, skills: peeking);
        await slash(tester, h);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await settle(tester);
        expect(field(tester), '/retomar ');
        expect(peeked, isEmpty);
      });
    });
  });
}
