import 'package:egeon_deck/features/chat/domain/entities/chat_markdown.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/md_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/eg_host.dart';

/// O markdown da bolha (decisão 90): a tabela que o agente escreve vira tabela,
/// não barras cruas, e o link abre no clique.
void main() {
  Map<String, Object?> cell(String text) => {'kind': 'text', 'text': text};
  final wire = <String, Object?>{
    'kind': 'table',
    'header': [
      [cell('parte')],
      [cell('Figma')],
    ],
    'rows': [
      [
        [
          {'kind': 'bold', 'text': 'Título'},
        ],
        [cell('16')],
      ],
      [
        [cell('Lista')],
        [
          {'kind': 'code', 'text': '40'},
        ],
      ],
    ],
  };

  test('o bloco table do core vira MdTable com as células', () {
    final table = MdBlock.fromMap(wire) as MdTable;
    expect(table.header.map((c) => c.single.plain), ['parte', 'Figma']);
    expect(table.rows, hasLength(2));
    expect(table.rows.first.first.single, isA<MdBold>());
    expect(table.rows.last.last.single, isA<MdCode>());
  });

  testWidgets('a bolha desenha a tabela, sem barras', (tester) async {
    await tester.pumpWidget(
      egHost(
        SizedBox(width: 500, child: MdColumn(blocks: [MdBlock.fromMap(wire)])),
      ),
    );
    expect(find.byKey(const ValueKey('md-table')), findsOneWidget);
    final table = tester.widget<Table>(find.byKey(const ValueKey('md-table')));
    expect(table.children, hasLength(3));
    expect(find.textContaining('|'), findsNothing);
    expect(find.textContaining('Título'), findsOneWidget);
  });

  testWidgets('o link na bolha abre no clique, mesmo dentro da seleção da '
      'thread', (tester) async {
    final opened = <String>[];
    await tester.pumpWidget(
      egHost(
        SelectableRegion(
          selectionControls: emptyTextSelectionControls,
          focusNode: FocusNode(),
          child: MdColumn(
            blocks: const [
              MdParagraph([
                MdText('abre '),
                MdLink('https://egeon.dev', 'https://egeon.dev'),
              ]),
            ],
            onLink: opened.add,
          ),
        ),
      ),
    );
    await tester.tapOnText(find.textRange.ofSubstring('egeon.dev'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(opened, ['https://egeon.dev']);
  });
}
