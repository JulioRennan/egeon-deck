import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_fixtures.dart';
import 'chat_page_test.dart' show deliver, mount;

/// O que o ⌘C da conversa copia.
Future<String?> _copied(WidgetTester tester) async {
  String? copied;
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String?;
      }
      return null;
    },
  );
  final region = tester.state<SelectableRegionState>(
    find.byType(SelectableRegion).first,
  );
  Actions.maybeInvoke(region.context, CopySelectionTextIntent.copy);
  Actions.maybeInvoke(
    tester.element(find.textContaining('Resposta').first),
    CopySelectionTextIntent.copy,
  );
  await tester.pump();
  return copied;
}

Rect _text(WidgetTester tester, String text) => tester.getRect(
  find.byWidgetPredicate(
    (w) => w is RichText && w.text.toPlainText().contains(text),
  ),
);

void main() {
  testWidgets('a seleção fica quando o mouse passa por outros balões', (
    tester,
  ) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      conversation(2),
      participants: const [frontInfo],
    );
    final from = _text(tester, 'Resposta 0');
    final other = _text(tester, 'Resposta 1');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1090, 5));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(from.topLeft + const Offset(2, 6));
    await tester.pump();
    await mouse.down(from.topLeft + const Offset(2, 6));
    await tester.pump();
    await mouse.moveTo(from.topLeft + const Offset(40, 6));
    await tester.pump();
    await mouse.moveTo(Offset(from.right - 2, from.top + 6));
    await tester.pump();
    await mouse.up();
    await tester.pump();
    final selected = await _copied(tester);
    expect(selected, contains('esposta 0'), reason: 'arrastar seleciona');

    await mouse.moveTo(other.center);
    await tester.pump();
    expect(
      find.byKey(const ValueKey('chat-reply')),
      findsOneWidget,
      reason: 'a setinha de responder aparece no outro balão',
    );
    expect(await _copied(tester), selected, reason: 'sobre outro balão');
    await mouse.moveTo(from.center);
    await tester.pump();
    expect(await _copied(tester), selected, reason: 'de volta ao dela');
    await mouse.moveTo(const Offset(1090, 5));
    await tester.pump();
    expect(await _copied(tester), selected, reason: 'fora dos balões');
  });

  testWidgets('a seleção que atravessa balões vai até onde o mouse solta', (
    tester,
  ) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      conversation(2),
      participants: const [frontInfo],
    );
    final from = _text(tester, 'Resposta 0');
    final to = _text(tester, 'Resposta 1');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1090, 5));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(from.topLeft + const Offset(2, 6));
    await tester.pump();
    await mouse.down(from.topLeft + const Offset(2, 6));
    await tester.pump();
    for (var step = 1; step <= 10; step++) {
      await mouse.moveTo(
        Offset.lerp(
          from.topLeft + const Offset(2, 6),
          Offset(to.right - 2, to.top + 6),
          step / 10,
        )!,
      );
      await tester.pump();
    }
    await mouse.up();
    await tester.pump();
    final copied = await _copied(tester);
    expect(copied, contains('esposta 0'));
    expect(copied, contains('Resposta 1'));
  });

  testWidgets('a palavra do clique duplo fica quando o mouse sai do balão', (
    tester,
  ) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      conversation(2),
      participants: const [frontInfo],
    );
    final from = _text(tester, 'pergunta 1');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1090, 5));
    addTearDown(mouse.removePointer);
    final at = from.topLeft + const Offset(12, 8);
    await mouse.moveTo(at);
    await tester.pump();
    for (var i = 0; i < 2; i++) {
      await mouse.down(at);
      await tester.pump(const Duration(milliseconds: 30));
      await mouse.up();
      await tester.pump(const Duration(milliseconds: 30));
    }
    expect(await _copied(tester), 'pergunta');
    await mouse.moveTo(const Offset(1090, 5));
    await tester.pump();
    expect(await _copied(tester), 'pergunta', reason: 'fora do balão');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('a seleção fica depois de rolar e passar o mouse', (
    tester,
  ) async {
    final repository = await mount(tester, size: const Size(1100, 700));
    await deliver(
      tester,
      repository,
      1,
      conversation(12),
      participants: const [frontInfo],
    );
    final from = _text(tester, 'pergunta 11');
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(1090, 5));
    addTearDown(mouse.removePointer);
    await mouse.moveTo(from.topLeft + const Offset(2, 6));
    await tester.pump();
    await mouse.down(from.topLeft + const Offset(2, 6));
    await tester.pump();
    await mouse.moveTo(from.topLeft + const Offset(40, 6));
    await tester.pump();
    await mouse.moveTo(Offset(from.right - 2, from.top + 6));
    await tester.pump();
    await mouse.up();
    await tester.pump();
    final selected = await _copied(tester);
    expect(selected, isNotNull);
    tester
        .state<ScrollableState>(
          find
              .ancestor(
                of: find.textContaining('pergunta 11'),
                matching: find.byType(Scrollable),
              )
              .first,
        )
        .position
        .jumpTo(120);
    await tester.pump();
    expect(await _copied(tester), selected, reason: 'rolar não muda');
    final now = _text(tester, 'pergunta 11');
    await mouse.moveTo(const Offset(1090, 5));
    await tester.pump();
    await mouse.moveTo(now.center);
    await tester.pump();
    expect(await _copied(tester), selected, reason: 'sobre o balão dela');
    await mouse.moveTo(const Offset(1090, 5));
    await tester.pump();
    expect(await _copied(tester), selected, reason: 'fora do balão');
  });
}
