import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_block_view.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/message_quote_chips.dart';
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
}
