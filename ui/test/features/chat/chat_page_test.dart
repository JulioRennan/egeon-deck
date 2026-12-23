import 'package:egeon_deck/features/node/card/domain/entities/card_activity.dart'
    show ActivityTone;
import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_completion.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_deck/core/domain/repository/conversation_requests.dart';
import 'package:egeon_deck/core/adapters/injector.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_update.dart';
import 'package:egeon_deck/features/chat/presentation/page/chat_page.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_thread_view.dart';
import 'package:egeon_deck/features/node/terminal/presentation/widgets/terminal_body.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:egeon_deck/commons/widgets/eg/diff_view.dart';
import 'package:egeon_deck/commons/widgets/shell_layers.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_composer.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/permission_tray.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_header.dart';
import 'package:egeon_deck/commons/widgets/eg/status_dot.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import '../../support/fake_agent_repository.dart';
import '../../support/fake_chat_repository.dart';
import '../../support/fake_terminal_repository.dart';
import '../../support/hand_cursor.dart';
import '../../support/inject_fakes.dart';
import '../../support/overlay_host.dart';

import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_deck/core/domain/entities/message_quote.dart';
import 'package:egeon_deck/core/domain/repository/file_quotes.dart';
import 'package:egeon_deck/features/chat/domain/errors/chat_error.dart';

Map<String, Object?> blockMap(Map<String, Object?> extra) => {
  'messageKey': 'r|u1',
  'first': false,
  'last': false,
  'depth': 0,
  'from': front,
  ...extra,
};

Future<FakeChatRepository> mount(
  WidgetTester tester, {
  Size size = const Size(800, 500),
  String? colorName,
  ChatPanel? panel,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repository = FakeChatRepository();
  injectFakes(
    chat: repository,
    terminals: FakeTerminalRepository(),
    agent: (_) => FakeAgentRepository(),
  );
  await tester.pumpWidget(
    overlayHost(
      ChatPage(workbenchId: 'b1', colorName: colorName, panel: panel),
      size: size,
    ),
  );
  return repository;
}

Future<void> deliver(
  WidgetTester tester,
  FakeChatRepository repository,
  int rev,
  List<ChatBlock> blocks, {
  List<ChatParticipantInfo>? participants,
  PermissionRequest? permission,
  List<PermissionRequest>? permissions,
}) async {
  repository.reset(
    rev,
    blocks,
    participants: participants,
    permissions: permissions ?? [?permission],
  );
  await tester.pump();
  await tester.pump();
  await tester.pump();
}

ScrollController controllerOf(WidgetTester tester) => tester
    .state<ChatThreadViewState>(find.byType(ChatThreadView))
    .scroll
    .controller;

void main() {
  // O privado está guardado na tela (decisão 68); os testes dele seguem.
  setUp(() => privateRooms = true);
  tearDown(() => privateRooms = false);
  testWidgets('o composer flutua embaixo e a última mensagem fica acima dele', (
    tester,
  ) async {
    final repository = await mount(tester);
    await deliver(tester, repository, 1, conversation(8));
    await tester.pumpAndSettle();
    final composer = tester.getRect(find.byType(ChatComposer));
    expect(composer.bottom, 500 - ShellLayers.bottomMargin);
    final last = tester.getRect(
      find.textContaining('Resposta 7 com texto', findRichText: true),
    );
    expect(last.bottom, lessThanOrEqualTo(composer.top));
    // A lista ocupa a altura toda por baixo do cartão de vidro, abaixo do
    // cabeçalho da conversa.
    expect(
      tester.getSize(find.byType(ChatThreadView)).height,
      500 - ChatHeader.height,
    );
  });

  testWidgets('sem mensagem nenhuma, o convite em display', (tester) async {
    final repository = await mount(tester);
    await deliver(tester, repository, 1, const []);
    expect(find.byKey(const ValueKey('chat-empty')), findsOneWidget);
    expect(find.text('Peça algo ao time'), findsOneWidget);
    await deliver(tester, repository, 2, conversation(1));
    expect(find.byKey(const ValueKey('chat-empty')), findsNothing);
  });

  testWidgets('mostra a conversa: prompt, cabeçalho, prosa', (tester) async {
    final repository = await mount(tester, size: const Size(800, 640));
    await deliver(tester, repository, 1, conversation(2));
    expect(find.text('pergunta 0'), findsOneWidget);
    expect(find.text('front'), findsWidgets);
    expect(
      find.text('deck/front'),
      findsNothing,
      reason: 'o cabeçalho não escreve o endereço',
    );
    expect(
      find.textContaining('Resposta 1 com texto', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('o uso de skill vira passo; a mudança, linha fora do balão', (
    tester,
  ) async {
    final repository = await mount(tester);
    final use = ChatBlock.fromMap(
      blockMap({'id': 'b|u1|2', 'kind': 'skill', 'name': 'revisao-de-pr'}),
    );
    final note = ChatBlock.fromMap({
      'id': 'n|1',
      'messageKey': 'n|1',
      'kind': 'skillsNote',
      'text':
          'você adicionou revisao-de-pr a front · vale na próxima mensagem '
          'dele',
      'action': 'added',
      'skills': ['revisao-de-pr'],
      'node': 'front',
      'at': '1970-01-01T00:17:30.000Z',
      'first': true,
      'last': true,
      'depth': 0,
    });
    await deliver(tester, repository, 1, [header(1), use, prose(1), note]);
    final step = find.byKey(const ValueKey('chat-skill-use-b|u1|2'));
    expect(step, findsOneWidget);
    expect(
      find.descendant(
        of: step,
        matching: find.text('Usou a skill revisao-de-pr', findRichText: true),
      ),
      findsOneWidget,
    );
    final line = find.byKey(const ValueKey('chat-skills-note-n|1'));
    expect(line, findsOneWidget);
    final text = tester.widget<RichText>(
      find.descendant(of: line, matching: find.byType(RichText)),
    );
    expect(
      text.text.toPlainText(),
      'você adicionou revisao-de-pr a front · vale na próxima mensagem dele',
    );
    // A skill em mono; o resto, o texto do core como veio.
    final spans = <TextSpan>[];
    text.text.visitChildren((span) {
      if (span is TextSpan && span.text != null) spans.add(span);
      return true;
    });
    expect(spans.map((s) => s.text), [
      'você adicionou ',
      'revisao-de-pr',
      ' a ',
      'front',
      ' · vale na próxima mensagem dele',
    ]);
    expect(spans[1].style?.fontFamily, isNot(spans[0].style?.fontFamily));
  });

  testWidgets('o código é pintado pelo tipo de cada trecho', (tester) async {
    final repository = await mount(tester);
    final code = ChatBlock.fromMap(
      blockMap({
        'id': 'b|u1|1',
        'kind': 'code',
        'code': 'let a = 1',
        'language': 'swift',
        'spans': [
          [
            {'kind': 'keyword', 'text': 'let'},
            {'kind': 'plain', 'text': ' a = '},
            {'kind': 'number', 'text': '1'},
          ],
        ],
      }),
    );
    await deliver(tester, repository, 1, [header(1), code]);
    final colors = <String, Color?>{};
    for (final widget in tester.widgetList<RichText>(find.byType(RichText))) {
      widget.text.visitChildren((span) {
        if (span is TextSpan && span.text == 'let') {
          colors['let'] = span.style?.color;
        }
        if (span is TextSpan && span.text == '1') {
          colors['1'] = span.style?.color;
        }
        return true;
      });
    }
    expect(colors['let'], EgeonColors.dark.synKeyword);
    expect(colors['1'], EgeonColors.dark.synNumber);
    expect(colors['let'], isNot(colors['1']));
  });

  testWidgets('o passo recolhido é só o título; o clique nele manda abrir', (
    tester,
  ) async {
    final repository = await mount(tester);
    final step = ChatBlock.fromMap(
      blockMap({
        'id': 'b|u1|3',
        'kind': 'step',
        'expanded': false,
        'step': {
          'glyph': r'$',
          'text': 'Roda',
          'detail': 'swift test',
          'isError': false,
        },
      }),
    );
    await deliver(tester, repository, 1, [header(1), step]);
    expect(find.textContaining('Roda'), findsOneWidget);
    expect(find.text('swift test'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('step-title')));
    await tester.pump();
    expect(repository.steps, ['b|u1|3']);
  });

  testWidgets('aberto mostra comando e saída; só o título responde ao clique', (
    tester,
  ) async {
    final repository = await mount(tester);
    final step = ChatBlock.fromMap(
      blockMap({
        'id': 'b|u1|3',
        'kind': 'step',
        'expanded': true,
        'step': {
          'glyph': r'$',
          'text': 'Roda',
          'detail': 'swift test',
          'output': 'ok',
          'isError': false,
        },
      }),
    );
    await deliver(tester, repository, 1, [header(1), step]);
    expect(find.text('swift test'), findsOneWidget);
    expect(find.text('ok'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('step-body')));
    await tester.pump();
    expect(
      repository.steps,
      isEmpty,
      reason: 'o corpo é texto para ler e copiar',
    );

    await tester.tap(find.byKey(const ValueKey('step-title')));
    await tester.pump();
    expect(repository.steps, ['b|u1|3']);
  });

  testWidgets('passo sem comando nem saída não tem o que abrir', (
    tester,
  ) async {
    final repository = await mount(tester);
    final step = ChatBlock.fromMap(
      blockMap({
        'id': 'b|u1|3',
        'kind': 'step',
        'expanded': false,
        'step': {'glyph': '→', 'text': 'Lê a.swift', 'isError': false},
      }),
    );
    await deliver(tester, repository, 1, [header(1), step]);
    await tester.tap(find.byKey(const ValueKey('step-title')));
    await tester.pump();
    expect(repository.steps, isEmpty);
  });

  testWidgets('a capa resume o trecho numa linha; o clique avança o nível', (
    tester,
  ) async {
    final repository = await mount(tester);
    final group = ChatBlock.fromMap(
      blockMap({
        'id': 'g|u1|0',
        'kind': 'group',
        'count': 3,
        'summary': 'Pensou e executou 2 comandos',
        'lastStep': 'três',
        'level': 'summary',
      }),
    );
    await deliver(tester, repository, 1, [header(1), group]);
    expect(find.text('Pensou e executou 2 comandos'), findsOneWidget);
    await tester.tap(find.text('Pensou e executou 2 comandos'));
    await tester.pump();
    expect(repository.groups, ['g|u1|0']);
  });

  testWidgets('o diff pinta o que entra, o que sai e a posição', (
    tester,
  ) async {
    final repository = await mount(tester);
    final diff = ChatBlock.fromMap(
      blockMap({
        'id': 'b|u1|4',
        'kind': 'diff',
        'file': 'a.swift',
        'diff': ['@@ -1 +1 @@', '-a', '+b'],
      }),
    );
    await deliver(tester, repository, 1, [header(1), diff]);
    expect(find.text('a.swift'), findsOneWidget);
    final view = tester.widget<DiffView>(find.byType(DiffView));
    expect(view.added, 1);
    expect(view.removed, 1);
    expect(view.filename, 'a.swift');
    // Lado a lado: a remoção à esquerda, a adição à direita, na mesma linha.
    final row = view.rows.firstWhere((r) => r.fold == null);
    expect(row.left!.sign, DiffSign.removed);
    expect(row.left!.text, 'a');
    expect(row.right!.sign, DiffSign.added);
    expect(row.right!.text, 'b');
    expect(view.rows.first.fold, '@@ -1 +1 @@');
  });

  testWidgets(
    'o status ao vivo diz o que o agente faz; pedir permissão é laranja',
    (tester) async {
      final repository = await mount(tester);
      ChatBlock status(String state) => ChatBlock.fromMap(
        blockMap({
          'id': 's|u1',
          'kind': 'status',
          'last': true,
          'live': {'state': state},
        }),
      );
      await deliver(tester, repository, 1, [header(1), status('thinking')]);
      expect(find.textContaining('pensando…'), findsOneWidget);
      await deliver(tester, repository, 2, [header(1), status('asking')]);
      expect(find.text('precisa de você'), findsOneWidget);
      expect(find.byType(StatusDot), findsOneWidget, reason: 'o ponto pulsa');
    },
  );

  testWidgets('eco ainda não confirmado fica esmaecido', (tester) async {
    final repository = await mount(tester);
    await deliver(tester, repository, 1, [prompt(1, pending: true)]);
    final opacity = tester.widget<Opacity>(
      find
          .ancestor(of: find.text('pergunta 1'), matching: find.byType(Opacity))
          .first,
    );
    expect(opacity.opacity, 0.6);
  });

  testWidgets('a mensagem que espera o agente tem "Enviar agora"', (
    tester,
  ) async {
    final repository = await mount(tester);
    await deliver(tester, repository, 1, [prompt(1, pending: true)]);
    expect(find.text('Enviar agora'), findsNothing, reason: 'já está indo');

    await deliver(tester, repository, 2, [
      prompt(1, pending: true, held: true),
    ]);
    await tester.tap(find.text('Enviar agora'));
    await tester.pump();
    expect(repository.sentNow, ['p|u1']);

    await deliver(tester, repository, 3, [prompt(1)]);
    expect(find.text('Enviar agora'), findsNothing);
  });

  testWidgets(
    'revisão perdida pede a thread de novo, não aplica o diff torto',
    (tester) async {
      final repository = await mount(tester, size: const Size(800, 700));
      await deliver(tester, repository, 1, conversation(1));
      repository.thread = ChatThread(rev: 5, blocks: conversation(2));
      repository.push(
        ChatUpdate(workbench: 'b1', rev: 4, ops: [RemoveOp('p|u0')]),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(repository.snapshots, 1);
      expect(
        find.text('pergunta 1'),
        findsOneWidget,
        reason: 'veio do instantâneo',
      );
      expect(
        find.text('pergunta 0'),
        findsOneWidget,
        reason: 'o remove torto não valeu',
      );
    },
  );

  testWidgets('diff ilegível pede a thread inteira na hora', (tester) async {
    final repository = await mount(tester, size: const Size(800, 700));
    await deliver(tester, repository, 1, conversation(1));
    repository.thread = ChatThread(rev: 2, blocks: conversation(2));
    repository.push(const ChatUpdate.unreadable('b1'));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(repository.snapshots, 1);
    expect(find.text('pergunta 1'), findsOneWidget, reason: 'do instantâneo');
  });

  testWidgets('evento velho é descartado; só o buraco pede o instantâneo', (
    tester,
  ) async {
    final repository = await mount(tester);
    await deliver(tester, repository, 3, conversation(1));
    repository.push(
      ChatUpdate(workbench: 'b1', rev: 2, ops: [RemoveOp('p|u0')]),
    );
    repository.push(
      ChatUpdate(workbench: 'b1', rev: 3, ops: [RemoveOp('p|u0')]),
    );
    await tester.pump();
    await tester.pump();
    expect(repository.snapshots, 0, reason: 'velho não é buraco');
    expect(find.text('pergunta 0'), findsOneWidget, reason: 'e não se aplica');
  });

  testWidgets('os ops entram em ordem: insere, atualiza e remove', (
    tester,
  ) async {
    final repository = await mount(tester);
    await deliver(tester, repository, 1, conversation(1));
    repository.push(
      ChatUpdate(
        workbench: 'b1',
        rev: 2,
        ops: [InsertOp(3, prompt(7)), RemoveOp('p|u0')],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('pergunta 7'), findsOneWidget);
    expect(find.text('pergunta 0'), findsNothing);
  });

  testWidgets('o cubit assina ao nascer e cancela ao sair', (tester) async {
    final repository = await mount(tester);
    expect(repository.watchers, 1);
    await tester.pumpWidget(const SizedBox());
    expect(repository.watchers, 0);
  });

  group('rolagem', () {
    // A lista é invertida: o fim é o zero e o começo do que está carregado é o
    // deslocamento máximo.
    void toTop(WidgetTester tester) {
      final controller = controllerOf(tester);
      controller.jumpTo(controller.position.maxScrollExtent);
    }

    testWidgets('a conversa nasce no fim', (tester) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(20));
      final scroll = tester
          .state<ChatThreadViewState>(find.byType(ChatThreadView))
          .scroll;
      expect(scroll.isAtVeryBottom, isTrue);
      expect(controllerOf(tester).position.maxScrollExtent, greaterThan(0));
    });

    testWidgets('mensagem nova com você no fim: continua no fim', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(20));
      final scroll = tester
          .state<ChatThreadViewState>(find.byType(ChatThreadView))
          .scroll;
      repository.push(
        ChatUpdate(
          workbench: 'b1',
          rev: 2,
          ops: [
            InsertOp(60, prompt(99)),
            InsertOp(61, header(99)),
            InsertOp(62, prose(99)),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(
        scroll.isAtVeryBottom,
        isTrue,
        reason: 'parou no fim antigo: a linha nova não contou',
      );
      expect(find.text('pergunta 99'), findsOneWidget);
    });

    testWidgets('subiu para ler: a mensagem nova não puxa de volta', (
      tester,
    ) async {
      // A thread com os mesmos 500 de antes do cabeçalho da conversa.
      final repository = await mount(
        tester,
        size: const Size(800, 500 + ChatHeader.height),
      );
      await deliver(tester, repository, 1, conversation(20));
      toTop(tester);
      await tester.pump();
      // A primeira pergunta montada perto do topo é a que se está lendo.
      final reading = List.generate(
        20,
        (i) => find.text('pergunta $i'),
      ).firstWhere((f) => f.evaluate().isNotEmpty);
      final before = tester.getTopLeft(reading).dy;
      repository.push(
        ChatUpdate(workbench: 'b1', rev: 2, ops: [InsertOp(60, prompt(99))]),
      );
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(
        tester.getTopLeft(reading).dy,
        closeTo(before, 2),
        reason: 'o que se lia fica no mesmo ponto da tela',
      );
    });

    testWidgets('descida animada em curso conta como "no fim"', (tester) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(20));
      final scroll = tester
          .state<ChatThreadViewState>(find.byType(ChatThreadView))
          .scroll;
      toTop(tester);
      await tester.pump();
      expect(scroll.isAtBottom, isFalse);

      scroll.scrollToBottom(animated: true);
      await tester.pump();
      expect(scroll.scrollingToBottom, isTrue);
      expect(
        scroll.isAtBottom,
        isTrue,
        reason: 'descida a caminho conta como fim',
      );

      await tester.pumpAndSettle();
      expect(
        scroll.scrollingToBottom,
        isFalse,
        reason: 'a bandeira cai quando a descida acaba',
      );
      expect(scroll.isAtVeryBottom, isTrue);
    });

    testWidgets('pegar a thread na mão no meio da descida cancela a descida', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(20));
      final scroll = tester
          .state<ChatThreadViewState>(find.byType(ChatThreadView))
          .scroll;
      toTop(tester);
      await tester.pump();
      scroll.scrollToBottom(animated: true);
      await tester.pump(const Duration(milliseconds: 50));
      scroll.stopScrolling();
      expect(scroll.scrollingToBottom, isFalse);
      expect(
        scroll.isAtBottom,
        isFalse,
        reason: 'quem parou no meio fica onde parou',
      );
    });

    testWidgets('mandar de um ponto acima do fim leva ao fim', (tester) async {
      final repository = await mount(tester);
      await deliver(
        tester,
        repository,
        1,
        conversation(20),
        participants: const [frontInfo],
      );
      final controller = controllerOf(tester);
      toTop(tester);
      await tester.pump();

      await tester.enterText(find.byType(EditableText), 'e agora?');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      for (var i = 0; i < 4; i++) {
        await tester.pump();
      }
      expect(repository.sent.single.text, 'e agora?');
      expect(controller.position.pixels, lessThanOrEqualTo(1));
    });

    testWidgets('puxar o topo várias vezes pede o histórico uma vez só', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final repository = await mount(tester);
        await deliver(tester, repository, 1, conversation(20));
        toTop(tester);
        await tester.pump();
        // Com a física do macOS o topo rebate: cada movimento é um evento de
        // rolagem, e cada carga traria mais 60 mensagens.
        final gesture = await tester.startGesture(const Offset(400, 200));
        for (var i = 0; i < 8; i++) {
          await gesture.moveBy(const Offset(0, 40));
          await tester.pump(const Duration(milliseconds: 16));
        }
        await gesture.up();
        await tester.pumpAndSettle();
        expect(repository.more, 1);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets(
      'se o pedido de histórico falha, o próximo toque pede de novo',
      (tester) async {
        final repository = await mount(tester);
        repository.failMore = true;
        await deliver(tester, repository, 1, conversation(20));
        final controller = controllerOf(tester);
        toTop(tester);
        await tester.pump();
        await tester.pump();
        expect(repository.more, 1);
        controller.jumpTo(controller.position.maxScrollExtent - 50);
        await tester.pump();
        await tester.pump();
        expect(repository.more, 2, reason: 'a falha liberou o pedido');
      },
    );

    testWidgets('chegada de mais histórico libera o próximo pedido', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(20, start: 10));
      toTop(tester);
      await tester.pump();
      expect(repository.more, 1);

      await deliver(tester, repository, 2, conversation(30, start: 0));
      toTop(tester);
      await tester.pump();
      expect(repository.more, 2);
    });

    testWidgets('perto do topo (300 pt) pede; longe dele não', (tester) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(30));
      final controller = controllerOf(tester);
      controller.jumpTo(controller.position.maxScrollExtent / 2);
      await tester.pump();
      expect(repository.more, 0);
      controller.jumpTo(controller.position.maxScrollExtent - 250);
      await tester.pump();
      expect(repository.more, 1);
    });

    testWidgets('histórico novo por cima não tira do lugar quem está lendo', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(30, start: 10));
      final controller = controllerOf(tester);
      // Lendo a pergunta 12, perto do começo do que está carregado.
      controller.jumpTo(controller.position.maxScrollExtent - 300);
      await tester.pump();
      final before = tester.getTopLeft(find.text('pergunta 12')).dy;

      await deliver(tester, repository, 2, conversation(40, start: 0));
      for (var i = 0; i < 6; i++) {
        await tester.pump();
      }
      expect(
        find.text('pergunta 12'),
        findsOneWidget,
        reason: 'a linha que se lia continua na tela',
      );
      expect(
        tester.getTopLeft(find.text('pergunta 12')).dy,
        closeTo(before, 2),
        reason: 'e no mesmo ponto da tela',
      );
      expect(
        find.text('pergunta 0'),
        findsNothing,
        reason: 'o começo do que chegou fica acima, fora da tela',
      );
    });

    testWidgets('a setinha aparece quando você sobe e leva de volta ao fim', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(20));
      await tester.pumpAndSettle();
      final arrow = find.byKey(const ValueKey('chat-to-bottom'));
      expect(arrow, findsNothing, reason: 'no fim não há para onde descer');

      controllerOf(tester).jumpTo(600);
      await tester.pump();
      expect(arrow, findsOneWidget);
      await tester.tap(arrow);
      await tester.pumpAndSettle();
      final position = controllerOf(tester).position;
      expect(position.pixels, closeTo(0, 1));
      expect(arrow, findsNothing);
    });

    testWidgets(
      'clicar na resposta leva ao prompt dela, mesmo longe, e o acende',
      (tester) async {
        final repository = await mount(tester);
        await deliver(tester, repository, 1, conversation(20));
        await tester.pumpAndSettle();
        expect(find.text('pergunta 0'), findsNothing, reason: 'está longe');

        await tester.tap(find.byKey(const ValueKey('h|u19')));
        await tester.pump();
        await tester.pumpAndSettle(const Duration(milliseconds: 100));
        expect(find.text('pergunta 19'), findsOneWidget);

        final vista = tester.state<ChatThreadViewState>(
          find.byType(ChatThreadView),
        );
        vista.revealMessage('p|u0');
        await tester.pump();
        for (var i = 0; i < 6; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.text('pergunta 0'), findsOneWidget);
        Color? lit() {
          final box = tester.widget<AnimatedContainer>(
            find.ancestor(
              of: find.text('pergunta 0'),
              matching: find.byType(AnimatedContainer),
            ),
          );
          return (box.decoration as BoxDecoration?)?.color;
        }

        expect(lit()?.a, greaterThan(0), reason: 'acesa um instante');
        await tester.pumpAndSettle(const Duration(seconds: 1));
        expect(lit()?.a, 0);
      },
    );

    testWidgets('chegar ao começo pede mais histórico', (tester) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(20));
      toTop(tester);
      await tester.pump();
      expect(repository.more, greaterThan(0));
    });
  });

  testWidgets('o link da resposta abre pelo core', (tester) async {
    final repository = await mount(tester);
    await deliver(tester, repository, 1, [
      prompt(0),
      ChatBlock.fromMap({
        'id': 'b|u0|0',
        'messageKey': 'r|u0',
        'kind': 'prose',
        'first': true,
        'last': true,
        'depth': 0,
        'from': front,
        'blocks': [
          {
            'kind': 'paragraph',
            'spans': [
              {'kind': 'text', 'text': 'veja '},
              {
                'kind': 'link',
                'label': 'a doc',
                'url': 'https://example.com/docs',
              },
            ],
          },
        ],
      }),
    ]);
    await tester.tapOnText(find.textRange.ofSubstring('a doc'));
    await tester.pump();
    expect(repository.links, ['https://example.com/docs']);
  });

  group('composer', () {
    Future<FakeChatRepository> ready(
      WidgetTester tester, {
      List<ChatParticipantInfo> participants = const [frontInfo],
    }) async {
      final repository = await mount(tester);
      await deliver(
        tester,
        repository,
        1,
        conversation(2),
        participants: participants,
      );
      return repository;
    }

    testWidgets('Enter manda para o participante em foco; o campo esvazia', (
      tester,
    ) async {
      final repository = await ready(tester);
      expect(find.byKey(const ValueKey('composer-target')), findsOneWidget);
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'oi');
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(repository.sent.single.to, ['front']);
      expect(repository.sent.single.text, 'oi');
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        isEmpty,
      );
    });

    testWidgets(
      'recusado pelo core: o texto e o chip voltam e o aviso diz o porquê',
      (tester) async {
        final repository = await ready(tester);
        const cart = MessageQuote(path: 'src/cart.ts', from: 14, to: 16);
        inject<FileQuotes>().add('b1', cart);
        await tester.pump();
        await tester.pump();
        expect(
          find.byKey(const ValueKey('file-quote-cart.ts:14–16')),
          findsOne,
        );
        repository.refuseSend = const ChatRefused('o arquivo não existe mais');
        await tester.tap(find.byType(EditableText));
        await tester.pump();
        await tester.enterText(find.byType(EditableText), 'olha isto');
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        await tester.pump();
        expect(
          tester
              .widget<EditableText>(find.byType(EditableText))
              .controller
              .text,
          'olha isto',
        );
        expect(find.text('cart.ts:14–16'), findsOne);
        expect(find.text('A mensagem não foi enviada'), findsOne);
        expect(find.text('o arquivo não existe mais'), findsOne);
        await tester.pump(const Duration(seconds: 10));
      },
    );

    testWidgets('Shift+Enter não manda', (tester) async {
      final repository = await ready(tester);
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'oi');
      await tester.pump();
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(repository.sent, isEmpty);
    });

    testWidgets('texto vazio não manda; sem ninguém na conversa também não', (
      tester,
    ) async {
      final repository = await ready(tester, participants: const []);
      expect(find.byKey(const ValueKey('composer-target')), findsNothing);
      await tester.enterText(find.byType(EditableText), 'oi');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.sent, isEmpty);
    });

    testWidgets(
      'clicar num participante o põe em foco: o composer manda a ele',
      (tester) async {
        final repository = await ready(
          tester,
          participants: const [frontInfo, backInfo, shellInfo],
        );
        await tester.tap(find.byKey(const ValueKey('participant-back')));
        await tester.pump();
        await tester.enterText(find.byType(EditableText), 'oi');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('composer-send')));
        await tester.pump();
        expect(repository.sent.single.to, ['back']);
      },
    );

    testWidgets('Tab alterna entre os agentes, e só agentes', (tester) async {
      final repository = await ready(
        tester,
        participants: const [frontInfo, shellInfo, backInfo],
      );
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'a');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.sent.last.to, ['back']);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'b');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.sent.last.to, [
        'front',
      ], reason: 'o terminal não entra no Tab');
    });

    testWidgets(
      'clicar num shell mostra o terminal no lugar da thread e o composer '
      'manda para ele',
      (tester) async {
        final repository = await ready(
          tester,
          participants: const [frontInfo, liveShell],
        );
        expect(find.byType(TerminalBody), findsNothing);
        await tester.tap(find.byKey(const ValueKey('participant-sh1')));
        await tester.pump();

        expect(
          tester.widget<TerminalBody>(find.byType(TerminalBody)).nodeId,
          'deck.sh1',
          reason: 'a tela é a que o core manda, a mesma do canvas',
        );
        expect(find.byType(ChatThreadView), findsNothing);
        await tester.enterText(find.byType(EditableText).last, 'ls');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('composer-send')));
        await tester.pump();
        expect(repository.sent.single.to, ['sh1']);

        // Voltar a um agente devolve a thread.
        await tester.tap(find.byKey(const ValueKey('participant-front')));
        await tester.pump();
        expect(find.byType(TerminalBody), findsNothing);
        expect(find.byType(ChatThreadView), findsOneWidget);
      },
    );

    testWidgets(
      'o painel de baixo sabe o agente da conversa e o terminal já mostrado '
      'nela',
      (tester) async {
        final seen = <(String?, String?)>[];
        final repository = await mount(
          tester,
          panel: ({required child, agent, shownAbove}) {
            seen.add((agent, shownAbove));
            return Column(
              children: [
                Expanded(child: child),
                const SizedBox(key: ValueKey('panel'), height: 40),
              ],
            );
          },
        );
        await deliver(
          tester,
          repository,
          1,
          conversation(2),
          participants: const [frontInfo, backInfo, liveShell],
        );
        expect(find.byKey(const ValueKey('panel')), findsOneWidget);
        expect(seen.last, ('front', null));

        await tester.tap(find.byKey(const ValueKey('participant-back')));
        await tester.pump();
        expect(seen.last, ('back', null));

        // O shell no lugar da thread: o painel sabe que a tela dele já está
        // na conversa e não abre a segunda vista.
        await tester.tap(find.byKey(const ValueKey('participant-sh1')));
        await tester.pump();
        expect(seen.last, ('sh1', 'deck.sh1'));
      },
    );

    testWidgets('shell que morre com o foco devolve a thread', (tester) async {
      final repository = await ready(
        tester,
        participants: const [frontInfo, liveShell],
      );
      await tester.tap(find.byKey(const ValueKey('participant-sh1')));
      await tester.pump();
      expect(find.byType(TerminalBody), findsOneWidget);

      await deliver(
        tester,
        repository,
        2,
        conversation(2),
        participants: const [frontInfo, deadShell],
      );
      expect(find.byType(TerminalBody), findsNothing);
      expect(find.byType(ChatThreadView), findsOneWidget);
    });

    testWidgets('morto não recebe: o destino cai no primeiro agente vivo', (
      tester,
    ) async {
      final repository = await ready(
        tester,
        participants: const [deadFront, backInfo],
      );
      await tester.tap(find.byKey(const ValueKey('participant-front')));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'oi');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.sent.single.to, ['back']);
    });

    testWidgets(
      'a linha embaixo do nome é a que o core manda; morto não se clica',
      (tester) async {
        final repository = await ready(
          tester,
          participants: const [
            frontInfo,
            ChatParticipantInfo(
              id: 'back',
              address: 'deck/back',
              isAgent: true,
              activity: 'failed',
              status: 'falhou — problema de cobrança',
              statusTone: StatusTone.red,
            ),
            ChatParticipantInfo(
              id: 'sh1',
              address: 'deck/sh1',
              isAgent: false,
              activity: 'dead',
              status: 'terminal fechado',
              screen: 'deck.sh1',
            ),
          ],
        );
        expect(find.text('falhou — problema de cobrança'), findsOneWidget);
        expect(
          find.text('terminal fechado'),
          findsOneWidget,
          reason: 'a prévia diz o que acontece: o terminal fechou',
        );
        await tester.tap(find.byKey(const ValueKey('participant-sh1')));
        await tester.pump();
        expect(find.byType(TerminalBody), findsNothing);
        await tester.enterText(find.byType(EditableText), 'oi');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('composer-send')));
        await tester.pump();
        expect(repository.sent.single.to, ['front']);
      },
    );

    testWidgets('Tab pula o agente morto', (tester) async {
      final repository = await ready(
        tester,
        participants: const [frontInfo, deadBack, thirdInfo],
      );
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'a');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.sent.last.to, ['third']);
    });

    testWidgets(
      'o teclado vai ao composer ao entrar e ao escolher um participante',
      (tester) async {
        await ready(tester, participants: const [frontInfo, backInfo]);
        await tester.pump();
        EditableText field() =>
            tester.widget<EditableText>(find.byType(EditableText));
        expect(field().focusNode.hasFocus, isTrue, reason: 'ao entrar');

        field().focusNode.unfocus();
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('participant-back')));
        await tester.pump();
        expect(field().focusNode.hasFocus, isTrue, reason: 'ao escolher');
      },
    );

    testWidgets(
      'conversa pedida de fora: o teclado vai ao composer, para o agente',
      (tester) async {
        privateRooms = false;
        final repository = await ready(
          tester,
          participants: const [frontInfo, backInfo],
        );
        await tester.pump();
        EditableText field() =>
            tester.widget<EditableText>(find.byType(EditableText));
        field().focusNode.unfocus();
        await tester.pump();
        inject<ConversationRequests>().ask(
          const ConversationRequest('b1', agent: 'back'),
        );
        await tester.pump();
        await tester.pump();
        expect(field().focusNode.hasFocus, isTrue);
        await tester.enterText(find.byType(EditableText), 'oi');
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('composer-send')));
        await tester.pump();
        expect(repository.sent.last.to, ['back']);
      },
    );

    testWidgets('digitar não remonta a thread', (tester) async {
      await ready(tester);
      final view = tester.state<ChatThreadViewState>(
        find.byType(ChatThreadView),
      );
      final builds = view.builds;
      await tester.enterText(find.byType(EditableText), 'uma linha');
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'duas\nlinhas');
      await tester.pump();
      await tester.enterText(find.byType(EditableText), 'três\nlinhas\naqui');
      await tester.pump();
      expect(
        view.builds,
        builds,
        reason: 'o composer crescer não remonta a thread',
      );
    });

    testWidgets('onde se clica, o ponteiro diz', (tester) async {
      await ready(tester, participants: const [frontInfo, backInfo]);
      expectHandOnEveryClickable(tester);
    });
  });

  group('menu de @menção e /slash', () {
    Future<FakeChatRepository> ready(
      WidgetTester tester, {
      Size size = const Size(800, 500),
    }) async {
      final repository = await mount(tester, size: size);
      // Como o core manda (`chat/runtime.rs`): a menção já vem com `@` e o
      // `kind` é `agent`; o /comando traz a origem no `kind`.
      repository.completer = (text, caret) {
        if (text.startsWith('/')) {
          return ChatCompletion(
            items: [
              for (var i = 0; i < 12; i++)
                CompletionItem(
                  label: 'cmd$i',
                  insert: '/cmd$i ',
                  kind: i == 0 ? 'builtin' : 'user',
                  detail: 'comando $i',
                ),
            ],
            start: 0,
            end: caret,
          );
        }
        final at = text.lastIndexOf('@', caret);
        if (at < 0) return ChatCompletion.none(caret);
        return ChatCompletion(
          items: const [
            CompletionItem(
              label: '@rev',
              insert: '@rev ',
              kind: 'agent',
              detail: 'revisor',
            ),
            CompletionItem(label: '@back', insert: '@back ', kind: 'agent'),
          ],
          start: at,
          end: caret,
        );
      };
      await deliver(
        tester,
        repository,
        1,
        conversation(1),
        participants: const [frontInfo, backInfo],
      );
      return repository;
    }

    Future<void> type(WidgetTester tester, String text) async {
      await tester.tap(find.byType(EditableText));
      await tester.pump();
      await tester.enterText(find.byType(EditableText), text);
      await tester.pump();
      await tester.pump();
    }

    String fieldText(WidgetTester tester) =>
        tester.widget<EditableText>(find.byType(EditableText)).controller.text;

    testWidgets(
      'digitar @ pergunta ao core com o texto, o cursor e o destino',
      (tester) async {
        final repository = await ready(tester);
        await type(tester, 'pede ao @re');
        expect(repository.completions.last, (
          text: 'pede ao @re',
          caret: 11,
          to: 'front',
        ));
        expect(find.byKey(const ValueKey('completion-menu')), findsOneWidget);
        expect(find.text('@rev'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('completion-menu')),
            matching: find.text('revisor'),
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a lista de / diz de quem é, mostra dez e acompanha a seleção',
      (tester) async {
        await ready(tester, size: const Size(800, 760));
        await type(tester, '/');
        expect(
          find.text(
            'COMANDOS DE FRONT — Tab ou Enter completa · 12, role ou busque',
          ),
          findsOneWidget,
        );
        expect(find.text('★'), findsWidgets, reason: 'glifo da origem');
        expect(find.text('cmd11'), findsNothing, reason: 'fora da janela');
        for (var i = 0; i < 11; i++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
          await tester.pump();
        }
        expect(
          find.text('cmd11'),
          findsOneWidget,
          reason: 'a escolhida aparece',
        );
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(fieldText(tester), '/cmd11 ');
      },
    );

    testWidgets('com skills, o / separa as do agente, as da biblioteca e os '
        'comandos, e a mensagem vai crua ao core', (tester) async {
      final repository = await ready(tester, size: const Size(800, 760));
      // Como o core manda (contrato das skills): as do agente, as da
      // biblioteca que ele não tem e os comandos, nessa ordem.
      repository.completer = (text, caret) => ChatCompletion(
        items: const [
          CompletionItem(
            label: 'revisao-de-pr',
            insert: '/revisao-de-pr ',
            kind: 'skill',
            detail: 'Revisa diffs antes de abrir PR',
          ),
          CompletionItem(
            label: 'release-macos',
            insert: '/release-macos ',
            kind: 'skill:library',
            detail: 'Assinar e publicar o .dmg',
          ),
          CompletionItem(
            label: 'retomar',
            insert: '/retomar ',
            kind: 'builtin',
            detail: 'Retomar a conversa',
          ),
        ],
        start: 0,
        end: caret,
      );
      await type(tester, '/re');
      Finder inMenu(String text) => find.descendant(
        of: find.byKey(const ValueKey('completion-menu')),
        matching: find.text(text),
      );
      expect(inMenu('Skills de front'), findsOneWidget);
      expect(inMenu('Na biblioteca, fora de front'), findsOneWidget);
      expect(inMenu('Comandos'), findsOneWidget);
      expect(inMenu('/revisao-de-pr'), findsOneWidget);
      expect(inMenu('deste agente'), findsOneWidget);
      expect(inMenu('adicionar e usar'), findsOneWidget);
      expect(inMenu('retomar'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('completion-skills-footer')),
        findsOneWidget,
      );
      // Sem quem mostre as skills, o ⇥ não tem o que abrir: o rodapé cala.
      expect(
        find.byKey(const ValueKey('completion-skills-peek')),
        findsNothing,
      );
      // Com seções, o título dos comandos sai.
      expect(find.textContaining('COMANDOS DE'), findsNothing);
      expectHandOnEveryClickable(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(fieldText(tester), '/release-macos ');
      // A tradução para "use a skill …" é do core: vai o texto como está.
      repository.completer = (text, caret) => ChatCompletion.none(caret);
      await type(tester, '/release-macos sobe a 2.1');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(repository.sent.single.text, '/release-macos sobe a 2.1');
    });

    testWidgets('a menção tem título próprio', (tester) async {
      await ready(tester);
      await type(tester, 'pede ao @re');
      expect(find.text('MENCIONAR — o nome entra no prompt'), findsOneWidget);
    });

    testWidgets('sem gatilho o menu não aparece', (tester) async {
      await ready(tester);
      await type(tester, 'oi');
      expect(find.byKey(const ValueKey('completion-menu')), findsNothing);
    });

    testWidgets('Enter insere a sugestão no lugar do trecho — e não manda', (
      tester,
    ) async {
      final repository = await ready(tester);
      await type(tester, 'pede ao @re');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(fieldText(tester), 'pede ao @rev ');
      expect(repository.sent, isEmpty, reason: 'o Enter escolheu, não mandou');
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText))
            .controller
            .selection
            .baseOffset,
        13,
        reason: 'o cursor fica depois da sugestão',
      );
    });

    testWidgets('as setas escolhem a linha; Tab insere', (tester) async {
      await ready(tester);
      await type(tester, 'pede ao @re');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(fieldText(tester), 'pede ao @back ');
    });

    testWidgets('Esc fecha o menu sem mexer no texto', (tester) async {
      await ready(tester);
      await type(tester, 'pede ao @re');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      expect(find.byKey(const ValueKey('completion-menu')), findsNothing);
      expect(fieldText(tester), 'pede ao @re');
    });

    testWidgets('o clique numa sugestão a insere', (tester) async {
      await ready(tester);
      await type(tester, 'pede ao @re');
      await tester.tap(find.byKey(const ValueKey('completion-1')));
      await tester.pump();
      expect(fieldText(tester), 'pede ao @back ');
    });

    testWidgets('com o menu fechado o Enter volta a mandar', (tester) async {
      final repository = await ready(tester);
      await type(tester, 'oi');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(repository.sent.single.text, 'oi');
    });
  });

  group('participantes', () {
    testWidgets(
      'a lista tem a Geral, os agentes e os terminais, e o que fazem',
      (tester) async {
        final repository = await mount(tester);
        await deliver(
          tester,
          repository,
          1,
          conversation(1),
          participants: const [frontInfo, backInfo, shellInfo],
        );
        expect(
          find.byKey(const ValueKey('room-geral')),
          findsOneWidget,
          reason: 'a conversa da bancada no topo',
        );
        expect(
          find.text('revisor'),
          findsNothing,
          reason: 'sem a linha do papel',
        );
        expect(find.byKey(const ValueKey('activity-working')), findsOneWidget);
      },
    );

    testWidgets('sem participantes a coluna não aparece', (tester) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(1));
      expect(find.text('Participantes'), findsNothing);
    });

    testWidgets('a lista de participantes muda com o evento do core', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(
        tester,
        repository,
        1,
        conversation(1),
        participants: const [frontInfo],
      );
      repository.push(
        ChatUpdate(
          workbench: 'b1',
          rev: 2,
          ops: [
            ParticipantsOp([
              frontInfo,
              const ChatParticipantInfo(
                id: 'back',
                address: 'deck/back',
                isAgent: true,
                activity: 'asking',
                tone: ActivityTone.orange,
              ),
            ]),
          ],
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('participant-back')), findsOneWidget);
      expect(find.byKey(const ValueKey('activity-asking')), findsOneWidget);
    });
  });

  group('permissão', () {
    const tool = PermissionRequest(
      id: 'p1',
      tool: 'Bash',
      summary: 'rm -rf x',
      detail: 'apagar x',
      canAlwaysAllow: true,
      agent: 'front',
    );

    testWidgets(
      'a bandeja diz quem quer usar o quê, e os três botões respondem',
      (tester) async {
        final repository = await mount(tester);
        await deliver(
          tester,
          repository,
          1,
          conversation(1),
          participants: const [frontInfo],
          permission: tool,
        );
        expect(find.byKey(const ValueKey('permission-tray')), findsOneWidget);
        expect(
          find.textContaining('quer rodar', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('rm -rf x', findRichText: true),
          findsOneWidget,
          reason: 'o comando fica na mesma linha, em mono',
        );
        expect(find.text('apagar x'), findsOneWidget, reason: 'a descrição');

        await tester.tap(find.text('Permitir'));
        await tester.tap(find.text('Sempre'));
        await tester.tap(find.text('Negar'));
        await tester.pump();
        expect(repository.answers, [
          {'request': 'p1', 'answer': 'allow'},
          {'request': 'p1', 'answer': 'always'},
          {'request': 'p1', 'answer': 'deny'},
        ]);
      },
    );

    testWidgets('sem regra sugerida não há "Sempre"', (tester) async {
      final repository = await mount(tester);
      await deliver(
        tester,
        repository,
        1,
        conversation(1),
        permission: const PermissionRequest(id: 'p2', tool: 'Bash'),
      );
      expect(find.text('Sempre'), findsNothing);
      expect(find.text('Permitir'), findsOneWidget);
    });

    testWidgets('dois agentes pedindo ao mesmo tempo: as duas bandejas', (
      tester,
    ) async {
      final repository = await mount(tester, size: const Size(800, 700));
      await deliver(
        tester,
        repository,
        1,
        conversation(1),
        participants: const [frontInfo, backInfo],
        permissions: const [
          PermissionRequest(
            id: 'p1',
            tool: 'Bash',
            summary: 'ls',
            address: 'deck/front',
          ),
          PermissionRequest(
            id: 'p2',
            tool: 'Edit',
            summary: 'a.rs',
            address: 'deck/back',
          ),
        ],
      );
      expect(find.byKey(const ValueKey('permission-p1')), findsOneWidget);
      expect(find.byKey(const ValueKey('permission-p2')), findsOneWidget);
      expect(
        find.textContaining('back quer editar', findRichText: true),
        findsOneWidget,
        reason: 'o nome vem do endereço',
      );
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('permission-p2')),
          matching: find.text('Permitir'),
        ),
      );
      await tester.pump();
      expect(repository.answers.single, {'request': 'p2', 'answer': 'allow'});
    });

    testWidgets('a bandeja some quando o core diz que não há pedido', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(tester, repository, 1, conversation(1), permission: tool);
      repository.push(
        ChatUpdate(workbench: 'b1', rev: 2, ops: [const PermissionsOp([])]),
      );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey('permission-tray')), findsNothing);
    });

    testWidgets(
      'uma pergunta de uma só escolha: círculo, e envia no "Responder"',
      (tester) async {
        final repository = await mount(tester);
        await deliver(
          tester,
          repository,
          1,
          conversation(1),
          permission: const PermissionRequest(
            id: 'p8',
            tool: 'AskUserQuestion',
            questions: [
              PermissionQuestion(
                question: 'Qual cor?',
                header: 'Cor',
                options: ['azul', 'verde'],
              ),
            ],
          ),
        );
        expect(find.text('Cor · Qual cor?'), findsOneWidget);
        expect(find.text('escolha uma'), findsOneWidget);
        expect(chips(multi: false), findsNWidgets(2));
        await tester.tap(find.text('azul'));
        await tester.tap(find.text('verde'));
        await tester.pump();
        expect(repository.answers, isEmpty, reason: 'escolher não envia');
        await tester.tap(find.text('Responder'));
        await tester.pump();
        expect(repository.answers, [
          {'request': 'p8', 'choice': 'verde'},
        ]);
      },
    );

    testWidgets('"Recusar" nega a pergunta: o agente segue sem a resposta', (
      tester,
    ) async {
      final repository = await mount(tester);
      await deliver(
        tester,
        repository,
        1,
        conversation(1),
        permission: const PermissionRequest(
          id: 'p7',
          tool: 'AskUserQuestion',
          questions: [
            PermissionQuestion(question: 'Qual cor?', options: ['azul']),
          ],
        ),
      );
      await tester.tap(find.byKey(const ValueKey('permission-refuse')));
      await tester.pump();
      expect(repository.answers, [
        {'request': 'p7', 'answer': 'deny'},
      ]);
    });

    testWidgets(
      'várias perguntas juntam as escolhas e só enviam com "Responder"',
      (tester) async {
        // As perguntas e o cabeçalho da conversa não cabem em 500 de altura.
        final repository = await mount(
          tester,
          size: const Size(800, 500 + ChatHeader.height),
        );
        await deliver(
          tester,
          repository,
          1,
          conversation(1),
          permission: const PermissionRequest(
            id: 'p9',
            tool: 'AskUserQuestion',
            questions: [
              PermissionQuestion(
                question: 'Qual cor?',
                options: ['azul', 'verde'],
              ),
              PermissionQuestion(
                question: 'Quais frutas?',
                options: ['maçã', 'pera', 'uva'],
                multiSelect: true,
              ),
            ],
          ),
        );
        expect(
          find.byKey(const ValueKey('permission-refuse')),
          findsOneWidget,
          reason: 'junto do "Responder"',
        );
        expect(
          find.text('1 de 2 · escolha uma'),
          findsOneWidget,
          reason: 'cada pergunta diz qual é e de que tipo',
        );
        expect(find.text('2 de 2 · escolha uma ou mais'), findsOneWidget);
        expect(chips(multi: false), findsNWidgets(2));
        expect(chips(multi: true), findsNWidgets(3));
        await tester.tap(find.text('Responder'));
        await tester.pump();
        expect(repository.answers, isEmpty, reason: 'falta responder tudo');

        await tester.tap(find.text('azul'));
        await tester.tap(find.text('maçã'));
        await tester.tap(find.text('uva'));
        await tester.pump();
        await tester.tap(find.text('Responder'));
        await tester.pump();
        expect(repository.answers.single, {
          'request': 'p9',
          'answers': {
            'Qual cor?': ['azul'],
            'Quais frutas?': ['maçã', 'uva'],
          },
        });
      },
    );
  });
}

/// As opções da bandeja: círculo (uma escolha) ou quadrado (várias).
Finder chips({required bool multi}) =>
    find.byWidgetPredicate((w) => w is OptionTile && w.multi == multi);

const liveShell = ChatParticipantInfo(
  id: 'sh1',
  address: 'deck/sh1',
  isAgent: false,
  activity: 'ready',
  screen: 'deck.sh1',
);
const deadShell = ChatParticipantInfo(
  id: 'sh1',
  address: 'deck/sh1',
  isAgent: false,
  activity: 'dead',
  screen: 'deck.sh1',
);
const deadFront = ChatParticipantInfo(
  id: 'front',
  address: 'deck/front',
  isAgent: true,
  activity: 'dead',
);
const deadBack = ChatParticipantInfo(
  id: 'back',
  address: 'deck/back',
  isAgent: true,
  activity: 'dead',
);
const thirdInfo = ChatParticipantInfo(
  id: 'third',
  address: 'deck/third',
  isAgent: true,
);
