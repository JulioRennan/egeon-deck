import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_activity_bubble.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_composer.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_palette.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/message_frame.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import '../../support/eg_host.dart';
import 'chat_page_test.dart' show deliver, mount;

const _waiting = ChatParticipantInfo(
  id: 'back',
  address: 'deck/back',
  isAgent: true,
  activity: 'background',
  status: 'em segundo plano',
);

const _idle = ChatParticipantInfo(
  id: 'rev',
  address: 'deck/rev',
  isAgent: true,
  activity: 'ready',
  status: 'revisor',
);

ChatBlock _typing(String id) => ChatBlock.fromMap({
  'id': 't|$id',
  'messageKey': 't|$id',
  'kind': 'typing',
  'first': true,
  'last': true,
  'depth': 0,
  'from': {'id': id, 'address': 'deck/$id', 'isAgent': true, 'role': null},
});

void main() {
  // O privado está guardado na tela (decisão 68); os testes dele seguem.
  setUp(() => privateRooms = true);
  tearDown(() => privateRooms = false);
  test('o indicador é de quem sobe, trabalha, tenta de novo, espera em '
      'segundo plano ou espera você; no privado, só o dono', () {
    const people = [frontInfo, _waiting, _idle, shellInfo];
    expect(busyAgents(people, null).map((p) => p.id), ['front', 'back']);
    expect(busyAgents(people, 'back').map((p) => p.id), ['back']);
    expect(busyAgents(people, 'rev'), isEmpty);
    // Quem terminou ou pergunta também: o chat mostra que espera você.
    for (final activity in [
      'starting',
      'retrying',
      'awaiting',
      'waiting',
      'asking',
    ]) {
      final p = ChatParticipantInfo(
        id: 'x',
        address: 'deck/x',
        isAgent: true,
        activity: activity,
      );
      expect(busyAgents([p], null), [p], reason: activity);
    }
  });

  test(
    'a linha de "digitando" do core sai da Geral: o indicador a substitui',
    () {
      final blocks = [...conversation(1), _typing('front')];
      expect(benchBlocks(blocks).whereType<TypingBlock>(), isEmpty);
    },
  );

  testWidgets('na Geral, quem trabalha e quem espera aparecem no fim da '
      'conversa, embaixo da última mensagem', (tester) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      conversation(2),
      participants: const [frontInfo, _waiting, _idle],
    );
    final working = find.byKey(const ValueKey('chat-activity-working'));
    final waiting = find.byKey(const ValueKey('chat-activity-background'));
    expect(working, findsOneWidget);
    expect(waiting, findsOneWidget);
    expect(find.byType(ChatActivityBubble), findsNWidgets(2));
    expect(
      tester.widget<Text>(working).textSpan!.toPlainText(),
      'front está trabalhando',
      reason: 'uma linha, sem balão, sem repetir o verbo',
    );
    final last = tester.getBottomLeft(find.byKey(const ValueKey('b|u1|0')));
    expect(tester.getTopLeft(working).dy, greaterThan(last.dy));
    expect(tester.getTopLeft(waiting).dy, greaterThan(last.dy));

    await tester.tap(find.byKey(const ValueKey('participant-back')));
    await tester.pump();
    expect(waiting, findsOneWidget, reason: 'no privado do back, o dele');
    expect(working, findsNothing, reason: 'o front não é deste privado');

    await tester.tap(find.byKey(const ValueKey('participant-rev')));
    await tester.pump();
    expect(find.byType(ChatActivityBubble), findsNothing, reason: 'parado');
  });

  testWidgets('quem terminou fecha o balão da última fala com "terminou", '
      'dentro dele; o clique no chat o dá por visto', (tester) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      conversation(2),
      participants: const [
        ChatParticipantInfo(
          id: 'front',
          address: 'deck/front',
          isAgent: true,
          status: 'terminou',
        ),
      ],
    );
    final mark = find.byKey(const ValueKey('chat-waiting-waiting'));
    expect(
      tester.widget<Text>(mark).data,
      'terminou',
      reason: 'como no canvas',
    );
    expect(find.byType(ChatActivityBubble), findsNothing, reason: 'não solta');
    final bubble = find.ancestor(of: mark, matching: find.byType(BubbleSlice));
    expect(bubble, findsOneWidget, reason: 'dentro do balão do agente');
    expect(tester.widget<BubbleSlice>(bubble).last, isTrue);

    expect(repository.seens, 0);
    await tester.tapAt(tester.getCenter(mark));
    await tester.pump();
    expect(repository.seens, 1, reason: 'qualquer clique no chat');

    await tester.enterText(find.byType(EditableText), 'o');
    await tester.pump();
    expect(repository.seens, greaterThan(1), reason: 'digitar no composer');
  });

  testWidgets('um prompt novo sem resposta tira a marca da bolha antiga', (
    tester,
  ) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      [...conversation(2), prompt(3)],
      participants: const [
        ChatParticipantInfo(
          id: 'front',
          address: 'deck/front',
          isAgent: true,
          status: 'terminou',
        ),
      ],
    );
    final mark = find.byKey(const ValueKey('chat-waiting-waiting'));
    expect(
      find.descendant(of: find.byType(BubbleSlice), matching: mark),
      findsNothing,
      reason:
          'o turno novo ainda não tem fala: a marca não fica na bolha velha',
    );
    expect(
      find.byType(ChatActivityBubble),
      findsOneWidget,
      reason: 'foi para o fim da conversa, não sumiu',
    );
  });

  testWidgets(
    'responder (decisão 72): no hover, a setinha do balão abre o menu; '
    '"Responder" cita a mensagem no composer e ela vai junto no envio',
    (tester) async {
      final repository = await mount(tester, size: const Size(1100, 700));
      await deliver(
        tester,
        repository,
        1,
        conversation(2),
        participants: const [frontInfo],
      );
      final row = find.byKey(const ValueKey('b|u1|0'));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(row));
      await tester.pump();
      final arrow = tester.getRect(find.byKey(const ValueKey('chat-reply')));
      final bubble = tester.getRect(
        find
            .ancestor(
              of: find.byKey(const ValueKey('chat-reply')),
              matching: find.byType(Stack),
            )
            .first,
      );
      expect(arrow.top - bubble.top, 4, reason: 'dentro do balão, no topo');
      expect(bubble.right - arrow.right, 4, reason: 'no canto direito');
      expect(arrow.bottom, lessThanOrEqualTo(bubble.bottom));
      // SHOT
      await tester.tap(find.byKey(const ValueKey('chat-reply')));
      await tester.pump();
      await tester.tap(find.text('Responder'));
      await tester.pump();
      expect(find.byKey(const ValueKey('quote-clear')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(ChatComposer),
          matching: find.textContaining('Resposta 1 com texto'),
        ),
        findsOneWidget,
        reason: 'a citação no composer',
      );

      await tester.enterText(find.byType(EditableText), 'e o lint?');
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('composer-send')));
      await tester.pump();
      expect(repository.sent.single.quote, 'r|u1');
      await mouse.removePointer();
    },
  );

  testWidgets('clicar na linha não pula para a mensagem de origem', (
    tester,
  ) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      conversation(20),
      participants: const [frontInfo],
    );
    final list = tester.widget<ListView>(find.byType(ListView).first);
    final before = list.controller!.position.pixels;
    await tester.tap(find.byKey(const ValueKey('b|u19|0')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(list.controller!.position.pixels, before);
  });

  testWidgets('o agente citado no que ele faz agora fica na cor dele', (
    tester,
  ) async {
    const claude = ChatParticipantInfo(
      id: 'claude',
      address: 'deck/claude',
      isAgent: true,
      activity: 'working',
      status: 'consultando o papo…',
    );
    late EgeonColors colors;
    await tester.pumpWidget(
      egHost(
        Builder(
          builder: (context) {
            colors = context.eg;
            return const ChatActivityBubble(
              participant: claude,
              mentions: {'claude', 'papo'},
            );
          },
        ),
      ),
    );
    final rich = tester.widget<RichText>(
      find.descendant(
        of: find.byKey(const ValueKey('chat-activity-working')),
        matching: find.byType(RichText),
      ),
    );
    TextSpan? papo;
    rich.text.visitChildren((span) {
      if (span is TextSpan && span.text == 'papo') papo = span;
      return true;
    });
    expect(papo, isNotNull);
    expect(papo!.style!.color, ChatPalette.ofId(colors, 'papo'));
  });
}
