import 'package:egeon_deck/commons/utils/markdown.dart';
import 'package:flutter_test/flutter_test.dart';

/// O markdown de um arquivo em blocos, para a prévia (decisão 98): o que uma
/// spec usa, com as linhas de cada bloco para a revisão citar.
void main() {
  const spec = '''---
title: frete
---
# Frete grátis no carrinho

Pedidos acima de um valor mínimo
não pagam frete.\\
O resto continua.

## Regras de frete

- Subtotal ≥ `R\$ 299,00` → frete zero.
- Só para o **Sudeste**.
  - inclusive *capitais*
1. primeiro
2. segundo

> [!QUESTION]
> CEP vazio deve dar frete zero ou bloquear o checkout?

> [!NOTE] Vale só no site.

> citação comum

| campo | tipo |
|---|:---:|
| cep | `string` |
| peso \\| kg | número |

```ts
const x = 1;
```

---
<!-- escondido -->
Veja [o contrato](docs/c.md) e <https://egeon.dev>, ~~não~~ \\*literal\\*.
''';

  final blocks = parseMarkdown(spec);
  T block<T extends MdBlock>(int i) => blocks[i].block as T;

  test('cada bloco com as linhas dele; o cabeçalho YAML fica de fora', () {
    expect(
      [for (final b in blocks) b.block.runtimeType],
      [
        MdHeading,
        MdParagraph,
        MdHeading,
        MdBullet,
        MdBullet,
        MdBullet,
        MdNumbered,
        MdNumbered,
        MdAlert,
        MdAlert,
        MdQuote,
        MdTable,
        MdCodeBlock,
        MdRule,
        MdParagraph,
      ],
    );
    expect((blocks[0].from, blocks[0].to), (4, 4));
    expect((blocks[1].from, blocks[1].to), (6, 8), reason: 'parágrafo junto');
    expect((blocks[8].from, blocks[8].to), (18, 19));
    expect((blocks[11].from, blocks[11].to), (25, 28));
    expect((blocks[12].from, blocks[12].to), (30, 32));
  });

  test('títulos, quebra de linha e listas com recuo', () {
    expect(block<MdHeading>(0).level, 1);
    expect(mdPlain(block<MdHeading>(2).spans), 'Regras de frete');
    expect(
      block<MdParagraph>(1).plain,
      'Pedidos acima de um valor mínimo não pagam frete.\nO resto continua.',
      reason: 'linha comum junta; a barra no fim quebra',
    );
    final first = block<MdBullet>(3);
    expect(first.spans[1], isA<MdCode>());
    expect(first.spans[1].plain, r'R$ 299,00');
    expect(block<MdBullet>(4).spans[1], isA<MdBold>());
    expect(block<MdBullet>(5).depth, 1);
    expect(block<MdBullet>(5).spans.last, isA<MdItalic>());
    expect(block<MdNumbered>(6).plain, '1. primeiro');
  });

  test('alertas do GitHub: a pergunta aberta e os outros', () {
    final question = block<MdAlert>(8);
    expect(question.kind, MdAlertKind.question);
    expect(
      question.plain,
      'CEP vazio deve dar frete zero ou bloquear o checkout?',
    );
    final note = block<MdAlert>(9);
    expect(note.kind, MdAlertKind.note);
    expect(note.plain, 'Vale só no site.', reason: 'texto na mesma linha');
    expect(block<MdQuote>(10).plain, 'citação comum');
  });

  test('tabela, código e o resto', () {
    final table = block<MdTable>(11);
    expect([for (final h in table.header) mdPlain(h)], ['campo', 'tipo']);
    expect(table.rows, hasLength(2));
    expect(table.rows.first.last.single, isA<MdCode>());
    expect(mdPlain(table.rows.last.first), 'peso | kg');
    final code = block<MdCodeBlock>(12);
    expect(code.language, 'ts');
    expect(code.text, 'const x = 1;');
    final last = block<MdParagraph>(14);
    expect(last.spans.whereType<MdLink>().map((l) => l.url), [
      'docs/c.md',
      'https://egeon.dev',
    ]);
    expect(last.plain, endsWith('não *literal*.'));
  });

  test('link dentro do negrito e do itálico continua link', () {
    List<MdSpan> spans(String text) =>
        (parseMarkdown(text).single.block as MdParagraph).spans;

    final whole = spans('**[o contrato](docs/c.md)**').single as MdLink;
    expect((whole.label, whole.url), ('o contrato', 'docs/c.md'));

    final middle = spans('**Veja [o contrato](docs/c.md) antes**, hoje');
    expect(
      [for (final s in middle) s.runtimeType],
      [MdBold, MdLink, MdBold, MdText],
    );
    expect(mdPlain(middle), 'Veja o contrato antes, hoje');

    expect(spans('*[o contrato](docs/c.md)*').single, isA<MdLink>());
    expect(
      spans('**use `flutter test` aqui**').single.plain,
      'use flutter test aqui',
      reason: 'sem link, o negrito segue inteiro',
    );
  });

  test('a seleção cai nos blocos que a contêm, com o pedaço de cada um', () {
    final all = [for (final b in blocks) b.block];
    final one = locateSelection(all, 'frete zero ou bloquear')!;
    expect((one.first, one.last), (8, 8));
    final mark = one.marks[8]!;
    expect(
      all[8].plain.substring(mark.start, mark.end),
      'frete zero ou bloquear',
    );

    final across = locateSelection(all, 'Regras de frete\n\n• Subtotal ≥')!;
    expect((across.first, across.last), (2, 3));
    expect(across.marks[3]!.start, 0);

    expect(locateSelection(all, '   \n'), isNull);
    expect(locateSelection(all, 'nada disso aparece'), isNull);
  });

  test('sem fechamento, o marcador fica como texto', () {
    expect(mdPlain(parseInline('2 * 3 e `x')), '2 * 3 e `x');
    expect(mdPlain(parseInline('snake_case_name')), 'snake_case_name');
    expect(parseInline('![logo](a.png)').single.plain, 'logo');
  });
}
