import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_block_view.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/message_quote_chips.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import 'chat_blocks_test.dart' show blocksOf, fixture;

/// A bolha de uma mensagem com citações (decisão 98): o chip de cada trecho
/// e o comentário dele, e não o bloco de código que o agente lê.
void main() {
  testWidgets('a revisão aparece como chips com o comentário de cada um', (
    tester,
  ) async {
    final prompt = blocksOf(fixture('blocks')['blocks'])
        .whereType<PromptBlock>()
        .singleWhere((b) => b.quotes.isNotEmpty);
    await tester.pumpWidget(
      egHost(
        ChatBlockView(
          block: prompt,
          actions: ChatRowActions(
            onToggleStep: (_) {},
            onCycleGroup: (_) {},
            onQuote: (_) {},
          ),
        ),
      ),
    );
    expect(find.byType(MessageQuoteChips), findsOneWidget);
    expect(find.text('spec-checkout.md › Regras de frete'), findsOneWidget);
    expect(find.text('button.pagar · html'), findsOneWidget);
    expect(find.text(r'acima de R$ 200 não é grátis?'), findsOneWidget);
    expect(find.text('confere as duas', findRichText: true), findsOneWidget);
    expect(prompt.summary, 'confere as duas');
  });

  testWidgets('⌥-clique num link local de um agente pede a prévia web; '
      'clique comum e link de fora abrem no navegador', (tester) async {
    final opened = <String>[];
    final previews = <(String, String?)>[];
    final prose = ChatBlock.fromMap({
      'kind': 'prose',
      'id': 'p1',
      'message_key': 'm1',
      'first': true,
      'last': true,
      'from': {'id': 'front', 'address': 'deck/front', 'is_agent': true},
      'blocks': [
        {
          'kind': 'paragraph',
          'spans': [
            {'kind': 'text', 'text': 'subiu em '},
            {
              'kind': 'link',
              'label': 'localhost',
              'url': 'http://localhost:5173/',
            },
            {'kind': 'text', 'text': ' e '},
            {'kind': 'link', 'label': 'docs', 'url': 'https://egeon.dev'},
          ],
        },
      ],
    });
    await tester.pumpWidget(
      egHost(
        ChatBlockView(
          block: prose,
          actions: ChatRowActions(
            onToggleStep: (_) {},
            onCycleGroup: (_) {},
            onQuote: (_) {},
            onLink: opened.add,
            onPreview: (url, from) => previews.add((url, from)),
          ),
        ),
      ),
    );
    Future<void> tap(String text) async {
      await tester.tapOnText(find.textRange.ofSubstring(text));
      await tester.pump(const Duration(milliseconds: 500));
    }

    await tap('localhost');
    expect(opened, ['http://localhost:5173/']);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tap('localhost');
    await tap('docs');
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(previews, [('http://localhost:5173/', 'front')]);
    expect(opened.last, 'https://egeon.dev', reason: 'de fora, o navegador');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
