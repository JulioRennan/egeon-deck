import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_mobile/core/adapters/injector.dart';
import 'package:egeon_mobile/features/bench/presentation/page/bench_page.dart';
import 'package:egeon_mobile/features/chat/presentation/widgets/composer.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/design_team.dart';
import '../support/fake_computer.dart';
import '../support/phone.dart';

const _topic = 'file/loja/docs%2Fpedidos.md';
const _preview = BenchPage(benchId: 'loja', side: BenchSide.preview);

const _text = '''
# Pedidos

O banco de exemplo tem doze pedidos.

## Falta

A última página ainda espera teste.

Outra frase da mesma seção.

> [!QUESTION]
> Uso quarenta e cinco?

```
uma linha de código comprida demais para a largura de um celular em pé
```
''';

Finder _key(String name) => find.byKey(ValueKey(name));
Finder _says(String text) => find.textContaining(text, findRichText: true);

Future<void> _tap(WidgetTester tester, String name) async {
  await tester.tap(_key(name));
  await settle(tester);
}

/// Onde [word] está no documento.
Offset _at(WidgetTester tester, String word) {
  final shown = find.descendant(
    of: _key('preview-scroll'),
    matching: _says(word),
  );
  for (final element in shown.evaluate()) {
    final box = element.renderObject;
    if (box is! RenderParagraph) continue;
    final at = box.text.toPlainText().indexOf(word);
    final rect = box
        .getBoxesForSelection(
          TextSelection(baseOffset: at, extentOffset: at + word.length),
        )
        .first
        .toRect();
    return box.localToGlobal(rect.center);
  }
  throw StateError('não está na tela: $word');
}

/// Segura em [word] e, com [to], arrasta até lá antes de soltar.
Future<void> _hold(WidgetTester tester, String word, {String? to}) async {
  final finger = await tester.startGesture(_at(tester, word));
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  if (to != null) {
    await finger.moveTo(_at(tester, to));
    await tester.pump(const Duration(milliseconds: 50));
  }
  await finger.up();
  await settle(tester);
}

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(
    find.descendant(
      of: _key('comment-field'),
      matching: find.byType(EditableText),
    ),
    text,
  );
  await settle(tester);
}

Future<FakeComputer> _reading(
  WidgetTester tester, {
  String text = _text,
  Size size = const Size(390, 844),
}) async {
  final computer = designComputer();
  computer.topics[_topic] = fileNow('docs/pedidos.md', text: text);
  await showPhone(tester, _preview, computer: computer, size: size);
  return computer;
}

List<Object?> _quotes(EgeonMessage sent) => sent['quotes']! as List<Object?>;

void main() {
  // Um que falha no meio não derruba os seguintes.
  tearDown(Injector.reset);

  final phones = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });

  testWidgets('segurar escolhe a palavra, e arrastar aumenta o trecho', (
    tester,
  ) async {
    await _reading(tester);
    await tester.tapAt(_at(tester, 'banco'));
    await settle(tester);
    expect(_key('passage'), findsNothing, reason: 'tocar é só tocar');

    await _hold(tester, 'banco');
    expect(find.text('“banco”'), findsOne);
    await _hold(tester, 'exemplo', to: 'pedidos.');
    expect(_says('“exemplo tem doze pedidos'), findsOne);

    await _tap(tester, 'passage-drop');
    expect(_key('passage'), findsNothing);
    await _hold(tester, 'banco');
    await tester.tapAt(_at(tester, 'Falta'));
    await settle(tester);
    expect(_key('passage'), findsNothing, reason: 'tocou fora');
    await leavePhone(tester);
  }, variant: phones);

  testWidgets('um trecho de dois blocos vai com cada um na sua linha', (
    tester,
  ) async {
    await _reading(tester);
    await _hold(tester, 'espera', to: 'Outra');
    await _tap(tester, 'passage-cite');
    final chip = tester.widget<Composer>(find.byType(Composer)).quotes.single;
    expect(chip.snippet, 'espera teste.\nOutra');
    expect((chip.from, chip.to), (7, 9));
    await leavePhone(tester);
  });

  testWidgets('a palavra repetida marca a que o dedo segurou', (tester) async {
    await _reading(tester, text: 'um teste antes\n\nteste, outro e teste');
    final at = _at(tester, 'teste, outro e teste');
    await tester.longPressAt(at + const Offset(60, 0));
    await settle(tester);
    await _tap(tester, 'passage-comment');
    final reader = tester.widget<MarkdownReader>(find.byType(MarkdownReader));
    final mark = reader.marks.single;
    expect(mark.block, 1);
    expect(mark.range, (start: 15, end: 20));
    await leavePhone(tester);
  });

  testWidgets('a alça ajusta o trecho já escolhido', (tester) async {
    await _reading(tester);
    await _hold(tester, 'banco');
    final region = tester.state<SelectableRegionState>(
      find.byType(SelectableRegion),
    );
    final box = region.context.findRenderObject()! as RenderBox;
    final end = box.localToGlobal(region.selectionEndpoints.last.point);
    final finger = await tester.startGesture(end + const Offset(0, 4));
    await tester.pump(const Duration(milliseconds: 50));
    for (var i = 1; i <= 8; i++) {
      await finger.moveTo(
        Offset.lerp(end, _at(tester, 'exemplo') + const Offset(26, 4), i / 8)!,
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await finger.up();
    await settle(tester);
    expect(_says('“banco de exempl'), findsOne);
    await leavePhone(tester);
  }, variant: phones);

  testWidgets('enviar agora manda só esse, com as linhas e o trecho, e o bloco '
      'fica marcado', (tester) async {
    final computer = await _reading(tester);
    await _hold(tester, 'espera');
    await _tap(tester, 'passage-comment');
    expect(find.text('Comentário em Falta'), findsOne);
    expect(tester.testTextInput.isVisible, isTrue, reason: 'já pode escrever');
    await _tap(tester, 'comment-send');
    expect(computer.of('chat_send'), isEmpty, reason: 'sem texto não vai');
    await _type(tester, ' Escreve o teste ');
    await _tap(tester, 'comment-send');
    final sent = computer.of('chat_send').single;
    expect(sent['to'], ['back'], reason: 'quem gravou por último');
    expect(_quotes(sent), [
      {
        'path': 'docs/pedidos.md',
        'from': 7,
        'to': 7,
        'label': 'pedidos.md › Falta',
        'comment': 'Escreve o teste',
        'snippet': 'espera',
      },
    ]);
    expect(_key('comment'), findsNothing);
    expect(_key('marker-working'), findsOne);
    expect(_says('Enviado a '), findsOne);
    await leavePhone(tester);
  });

  testWidgets('a revisão junta, reabre, troca o texto, apaga e vai inteira', (
    tester,
  ) async {
    final computer = await _reading(tester);
    for (final (word, text) in [
      ('banco', 'Um'),
      ('espera', 'Dois'),
      ('Outra', 'Três'),
    ]) {
      await _hold(tester, word);
      await _tap(tester, 'passage-comment');
      await _type(tester, text);
      await _tap(tester, 'comment-add');
    }
    expect(computer.of('chat_send'), isEmpty);
    expect(_key('marker-count'), findsNWidgets(3));

    // Tocar no trecho marcado reabre o comentário dele.
    await tester.tapAt(_at(tester, 'espera'));
    await settle(tester);
    expect(find.text('Comentário 2 em Falta'), findsOne);
    await _type(tester, 'Dois, outra vez');
    await _tap(tester, 'comment-add');
    expect(_key('review-bar'), findsOne);

    await _tap(tester, 'review-count');
    expect(find.text('Dois, outra vez'), findsOne);
    await _tap(tester, 'review-delete-1');
    expect(find.text('Um'), findsNothing);
    await _tap(tester, 'review-item-2');
    expect(find.text('Comentário 2 em Falta'), findsOne);
    await _tap(tester, 'comment-delete');
    expect(_key('marker-count'), findsOne);

    await _tap(tester, 'review-send');
    final sent = computer.of('chat_send').single;
    expect(
      [for (final q in _quotes(sent)) (q! as Map)['comment']],
      ['Dois, outra vez'],
    );
    expect(_key('review-bar'), findsNothing);
    expect(_key('marker-working'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('descartar limpa a revisão e fecha a lista', (tester) async {
    await _reading(tester);
    await _hold(tester, 'banco');
    await _tap(tester, 'passage-comment');
    await _type(tester, 'Um');
    await _tap(tester, 'comment-add');
    await _tap(tester, 'review-count');
    await _tap(tester, 'review-discard');
    expect(find.text('Revisão'), findsNothing);
    expect(_key('marker-count'), findsNothing);
    expect(_key('review-bar'), findsNothing);
    await leavePhone(tester);
  });

  testWidgets('enviar pela lista fecha só a lista', (tester) async {
    final computer = await _reading(tester);
    await _hold(tester, 'banco');
    await _tap(tester, 'passage-comment');
    await _type(tester, 'Um');
    await _tap(tester, 'comment-add');
    await _tap(tester, 'review-count');
    await _tap(tester, 'review-list-send');
    expect(computer.of('chat_send'), hasLength(1));
    expect(find.text('Revisão'), findsNothing);
    expect(_key('preview-scroll'), findsOne);
    expect(_key('marker-working'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('o sinal segue o agente: pede você, para, termina e some', (
    tester,
  ) async {
    final computer = await _reading(tester);
    void back(String state) => computer.say({
      'topic': 'workbench/loja/nodes',
      'nodes': [
        {
          'id': 'back',
          'activity': {'state': state},
        },
      ],
    });
    Future<void> ask() async {
      await _hold(tester, 'espera');
      await _tap(tester, 'passage-comment');
      await _type(tester, 'Um');
      await _tap(tester, 'comment-send');
      back('working');
      await settle(tester);
      expect(_key('marker-working'), findsOne);
    }

    await ask();
    back('failed');
    await settle(tester);
    expect(_key('marker-failed'), findsOne);
    await tester.tapAt(_at(tester, 'espera'));
    await settle(tester);
    expect(_key('marker-failed'), findsNothing, reason: 'visto');

    await ask();
    back('asking');
    await settle(tester);
    expect(_key('marker-asking'), findsOne);
    await tester.tapAt(_at(tester, 'espera'));
    await settle(tester);
    expect(_key('composer'), findsOne, reason: 'leva à conversa');

    // Ele responde e termina com você na conversa: ao voltar, o que mudou
    // está destacado, e o ✓ ainda espera para ser visto.
    back('working');
    final changed = fileNow(
      'docs/pedidos.md',
      text: _text.replaceFirst('ainda espera teste', 'já tem teste'),
    );
    computer.topics[_topic] = changed;
    computer.say({'topic': _topic, ...changed});
    back('waiting');
    await tester.pump(const Duration(seconds: 5));
    await _tap(tester, 'side-preview');
    expect(_key('marker-done'), findsOne);
    double glow() => tester
        .widgetList<DecoratedBox>(_key('preview-arrival'))
        .map((b) => (b.decoration as BoxDecoration).color!.a)
        .reduce((a, b) => a > b ? a : b);
    expect(glow(), greaterThan(0.15));
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(_key('marker-done'), findsNothing);
    expect(glow(), greaterThan(0), reason: 'ainda sumindo');
    await tester.pump(const Duration(seconds: 7));
    expect(glow(), 0);
    await leavePhone(tester);
  });

  testWidgets('recusado, diz por quê e o que se escreveu fica', (tester) async {
    final computer = await _reading(tester);
    computer.refusals['chat_send'] = 'o back saiu da bancada';
    await _hold(tester, 'banco');
    await _tap(tester, 'passage-comment');
    await _type(tester, 'Um');
    await _tap(tester, 'comment-send');
    expect(find.text('o back saiu da bancada'), findsOne);
    expect(find.text('Um'), findsOne);
    expect(_key('marker-working'), findsNothing);
    await leavePhone(tester);
  });

  testWidgets('troca de agente, e a revisão toda vai para ele', (tester) async {
    final computer = designComputer();
    computer.topics[_topic] = fileNow('docs/pedidos.md', text: _text);
    computer.topics['files/loja'] = {
      ...?computer.topics['files/loja'],
      'agents': ['back', 'front'],
    };
    await showPhone(tester, _preview, computer: computer);
    await _hold(tester, 'banco');
    await _tap(tester, 'passage-comment');
    await _type(tester, 'Um');
    await _tap(tester, 'comment-agent');
    await _tap(tester, 'pick-front');
    expect(find.text('Um'), findsOne);
    await _tap(tester, 'comment-send');
    expect(computer.of('chat_send').single['to'], ['front']);
    await leavePhone(tester);
  });

  testWidgets('citar leva o trecho ao campo da conversa', (tester) async {
    await _reading(tester);
    await _hold(tester, 'espera');
    await _tap(tester, 'passage-cite');
    expect(_key('composer'), findsOne);
    expect(_key('quote-pedidos.md › Falta'), findsOne);
    await _tap(tester, 'side-preview');
    expect(_key('passage'), findsNothing);
    // Outro trecho da mesma seção é outra citação, com o mesmo nome.
    await _hold(tester, 'Outra');
    await _tap(tester, 'passage-cite');
    expect(_key('quote-pedidos.md › Falta'), findsNWidgets(2));
    await leavePhone(tester);
  });

  testWidgets('ir à conversa e voltar encontra o comentário como estava', (
    tester,
  ) async {
    await _reading(tester);
    await _hold(tester, 'banco');
    await _tap(tester, 'passage-comment');
    await _type(tester, 'Pela metade');
    await _tap(tester, 'side-chat');
    expect(_key('comment'), findsNothing);
    await _tap(tester, 'side-preview');
    expect(find.text('Pela metade'), findsOne);
    // Segurar outro trecho não leva embora o que se escreve.
    await _hold(tester, 'espera');
    expect(_key('passage'), findsNothing);
    expect(find.text('Pela metade'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('a pergunta do agente se responde inteira', (tester) async {
    final computer = await _reading(tester);
    await _tap(tester, 'preview-answer');
    await _type(tester, 'Usa sessenta');
    await _tap(tester, 'comment-send');
    final quote = _quotes(computer.of('chat_send').single).single! as Map;
    expect(quote['comment'], 'Usa sessenta');
    expect(quote.containsKey('snippet'), isFalse);
    expect((quote['from'], quote['to']), (11, 12));
    await leavePhone(tester);
  });

  testWidgets('com o teclado aberto, o trecho continua à vista', (
    tester,
  ) async {
    final long = [
      for (var i = 1; i <= 12; i++) 'Parágrafo número $i do documento.',
      'O alvo fica embaixo.',
      for (var i = 13; i <= 30; i++) 'Parágrafo número $i do documento.',
    ].join('\n\n');
    await _reading(tester, text: long);
    await leavePhone(tester);
  });

  testWidgets('deitado com o teclado, o painel cabe rolando', (tester) async {
    await _reading(tester, size: const Size(844, 390));
    await _hold(tester, 'banco');
    expect(_key('leave-full'), findsNothing);
    await _tap(tester, 'passage-comment');
    tester.view.viewInsets = const FakeViewPadding(bottom: 200 * 2);
    addTearDown(tester.view.resetViewInsets);
    await settle(tester);
    expect(tester.takeException(), isNull);
    await leavePhone(tester);
  });

  testWidgets('o voltar larga o trecho antes de sair da bancada', (
    tester,
  ) async {
    await _reading(tester);
    await _hold(tester, 'banco');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(_key('passage'), findsNothing);
    expect(_key('preview-scroll'), findsOne);
    await leavePhone(tester);
  });

  testWidgets('a leitura e o código continuam rolando com o dedo', (
    tester,
  ) async {
    await _reading(tester, text: '$_text\n${'Mais um parágrafo.\n\n' * 40}');
    ScrollPosition of(AxisDirection way) => tester
        .state<ScrollableState>(
          find
              .descendant(
                of: find.byType(MarkdownReader),
                matching: find.byWidgetPredicate(
                  (w) => w is Scrollable && w.axisDirection == way,
                ),
              )
              .first,
        )
        .position;
    await tester.dragFrom(_at(tester, 'uma linha'), const Offset(-120, 0));
    await settle(tester);
    expect(of(AxisDirection.right).pixels, greaterThan(40));
    await tester.dragFrom(_at(tester, 'espera'), const Offset(0, -200));
    await settle(tester);
    expect(of(AxisDirection.down).pixels, greaterThan(100));
    expect(_key('passage'), findsNothing);
    await leavePhone(tester);
  }, variant: phones);
}
