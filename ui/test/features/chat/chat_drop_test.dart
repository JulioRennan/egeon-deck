import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_queue.dart';
import 'package:egeon_deck/features/chat/presentation/cubit/chat_attachments_cubit.dart';
import 'package:egeon_deck/features/chat/presentation/page/chat_page.dart';
import 'package:egeon_deck/features/node/queue/domain/entities/prompt_queue.dart';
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

/// Arquivo solto em qualquer ponto da conversa do chat: o overlay "Solte para
/// anexar" cobre a conversa, a prévia entra no composer e o enviar leva os
/// caminhos no texto (decisão 67). O runner nativo é o canal do plugin.
void main() {
  const size = Size(1300, 800);

  Future<void> platform(WidgetTester tester, String method, Object args) =>
      tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'desktop_drop',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
  }

  Future<({FakeChatRepository chat, InMemoryQueueRepository queue})> mount(
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final chat = FakeChatRepository();
    final queue = InMemoryQueueRepository(queue: const PromptQueue());
    injectFakes(
      chat: chat,
      terminals: FakeTerminalRepository(),
      agent: (_) => FakeAgentRepository(),
      queue: (_) => queue,
    );
    await tester.pumpWidget(
      overlayHost(const ChatPage(workbenchId: 'b1'), size: size),
    );
    chat.reset(
      1,
      conversation(1),
      participants: const [frontInfo, backInfo],
      queues: const [ChatQueueInfo(id: 'fila', summary: '')],
    );
    await settle(tester);
    return (chat: chat, queue: queue);
  }

  /// Um ponto no meio da conversa, longe do composer: a coluna das conversas
  /// ocupa os primeiros 324.
  const over = [800.0, 300.0];
  final overlay = find.byKey(const ValueKey('chat-drop-overlay'));

  Future<void> drop(WidgetTester tester, List<String> paths) async {
    await platform(tester, 'entered', over);
    await platform(tester, 'performOperation_macos', [
      for (final path in paths) {'path': path, 'isDirectory': false},
    ]);
    await settle(tester);
  }

  testWidgets('o overlay aparece ao entrar e some ao sair', (tester) async {
    await mount(tester);
    expect(overlay, findsNothing);

    await platform(tester, 'entered', over);
    await tester.pump();
    expect(overlay, findsOneWidget);
    expect(find.text('Solte para anexar'), findsOneWidget);

    await platform(tester, 'exited', over);
    await tester.pump();
    expect(overlay, findsNothing);
  });

  testWidgets('soltar põe as prévias no composer e o ✕ tira uma', (
    tester,
  ) async {
    await mount(tester);
    await drop(tester, ['/tmp/print.png', '/tmp/notas.pdf']);

    expect(overlay, findsNothing, reason: 'soltar tira o overlay');
    expect(
      find.byKey(const ValueKey('attachment-/tmp/print.png')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('attachment-/tmp/notas.pdf')),
      findsOneWidget,
    );
    expect(find.text('notas.pdf'), findsOneWidget, reason: 'chip com o nome');

    await tester.tap(
      find.byKey(const ValueKey('attachment-remove-/tmp/print.png')),
    );
    await settle(tester);
    expect(
      find.byKey(const ValueKey('attachment-/tmp/print.png')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('attachment-/tmp/notas.pdf')),
      findsOneWidget,
    );
  });

  testWidgets('enviar leva o texto e os caminhos, e esvazia as prévias', (
    tester,
  ) async {
    final h = await mount(tester);
    await drop(tester, ['/tmp/a.png', '/tmp/um print.png']);
    await tester.enterText(find.byType(EditableText), 'olha isso');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await settle(tester);

    expect(
      h.chat.sent.single.text,
      "olha isso\n\n/tmp/a.png '/tmp/um print.png'",
    );
    expect(find.byKey(const ValueKey('attachment-/tmp/a.png')), findsNothing);
  });

  testWidgets('só com anexo, sem texto, o enviar também vale', (tester) async {
    final h = await mount(tester);
    await drop(tester, ['/tmp/a.png']);
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await settle(tester);
    expect(h.chat.sent.single.text, '/tmp/a.png');
  });

  testWidgets('na Fila, os caminhos vão no texto do item', (tester) async {
    promptQueues = true;
    addTearDown(() => promptQueues = false);
    final h = await mount(tester);
    await tester.tap(find.byKey(const ValueKey('composer-mode')));
    await settle(tester);
    await tester.tap(find.text('Pôr na fila'));
    await settle(tester);
    await drop(tester, ['/tmp/a.png']);
    await tester.enterText(find.byType(EditableText), 'depois veja');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);

    expect(h.chat.sent, isEmpty);
    expect(h.queue.queue.items.last.text, 'depois veja\n\n/tmp/a.png');
  });

  test('imagem sem arquivo vira caminho; soltar de novo não duplica', () async {
    final cubit = ChatAttachmentsCubit(savePng: (_) async => '/tmp/drop-1.png');
    addTearDown(cubit.close);
    await cubit.addPng(Uint8List.fromList([1, 2]));
    cubit.add(['/tmp/drop-1.png', '/tmp/b.txt']);
    expect(cubit.state.paths, ['/tmp/drop-1.png', '/tmp/b.txt']);
  });
}
