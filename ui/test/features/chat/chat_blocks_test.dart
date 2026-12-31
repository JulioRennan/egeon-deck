import 'dart:convert';
import 'dart:io';

import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_room.dart';
import 'package:egeon_deck/commons/utils/markdown.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_update.dart';
import 'package:flutter_test/flutter_test.dart';

// As fixtures são gravadas pelo core Rust: aqui só se prova que a UI lê o que
// ele fala e reconstrói a lista como ele a reconstrói.
Map<String, Object?> fixture(String name) => jsonDecode(
  File('../rust/crates/egeon-core/fixtures/chat/$name.json').readAsStringSync(),
) as Map<String, Object?>;

List<ChatBlock> blocksOf(Object? raw) => [
  for (final b in raw! as List<Object?>)
    ChatBlock.fromMap(b! as Map<String, Object?>),
];

void main() {
  final blocks = blocksOf(fixture('blocks')['blocks']);

  test('toda linha da fixture do core é lida, de todos os tipos', () {
    expect(blocks.map((b) => b.runtimeType.toString()).toSet(), {
      'PromptBlock',
      'HeaderBlock',
      'ProseBlock',
      'CodeBlock',
      'StepBlock',
      'GroupBlock',
      'DiffBlock',
      'ConversationBlock',
      'TypingBlock',
      'AnswerBlock',
      'SkillUseBlock',
      'SkillsNoteBlock',
      'PreviewBlock',
    });
  });

  test('o aviso da prévia é só do celular, e a linha que esta versão não '
      'conhece guarda o lugar (decisão 152)', () {
    final opened = blocks.whereType<PreviewBlock>().single;
    expect((opened.node, opened.tab), ('front', 'preview:docs/plano.md'));
    expect(opened.at, DateTime.utc(1970, 1, 1, 0, 17, 35));

    final next = ChatBlock.fromMap(const {
      'id': 'x1',
      'message_key': 'x1',
      'kind': 'coisa-de-amanha',
      'first': true,
      'last': true,
    });
    expect(next, isA<UnknownBlock>());
    expect(deskBlocks([opened, blocks.first, next]), [blocks.first]);
    final plain = [blocks.first];
    expect(deskBlocks(plain), same(plain));
  });

  test('a mensagem guarda as citações para o chip da bolha (decisão 98)', () {
    final prompt = blocks.whereType<PromptBlock>().singleWhere(
      (b) => b.quotes.isNotEmpty,
    );
    expect(prompt.text, 'confere as duas', reason: 'só o que se digitou');
    expect(
      [for (final q in prompt.quotes) q.chip],
      ['spec-checkout.md › Regras de frete', 'button.pagar · html'],
    );
    final first = prompt.quotes.first;
    expect((first.path, first.from, first.to), ('docs/spec-checkout.md', 7, 9));
    expect(first.comment, 'acima de R\$ 200 não é grátis?');
    expect(prompt.quotes.last.path, isNull);
  });

  test('o uso de skill e o aviso de mudança (decisão 93)', () {
    final use = blocks.whereType<SkillUseBlock>().single;
    expect(use.from.id, 'front');
    expect(use.name, 'revisao-de-pr');
    expect(use.bubble, 1);
    final note = blocks.whereType<SkillsNoteBlock>().single;
    expect(note.action, SkillsNoteAction.added);
    expect(note.skills, ['revisao-de-pr']);
    expect(note.node, 'front');
    expect(note.text, startsWith('você adicionou revisao-de-pr a front'));
    expect(note.at, DateTime.utc(1970, 1, 1, 0, 17, 30));
    // Não é de ninguém no balão; no privado, aparece no do agente citado.
    expect(roomBlocks([note], 'front'), [note]);
    expect(roomBlocks([note], 'back'), isEmpty);
  });

  test('a resposta a uma pergunta vem com quem perguntou e cada escolha', () {
    final answer = blocks.whereType<AnswerBlock>().single;
    expect(answer.to.id, 'front');
    expect(answer.refused, isFalse);
    expect(answer.bubble, 1, reason: 'corta a bolha do agente');
    expect(answer.items.map((i) => (i.header, i.question, i.multi, i.answer)), [
      ('Banco', 'Qual banco?', false, 'SQLite'),
      (null, 'Quais telas?', true, null),
    ]);
  });

  test('a linha da conversa privada vem marcada; as outras não', () {
    final quiet = blocks.firstWhere((b) => b.id == 'p|s1');
    expect(quiet.private, isTrue);
    expect(blocks.where((b) => b.private).length, 1);
  });

  test('a conversa entre agentes traz o resumo, as chaves e as mensagens', () {
    final talk = blocks.whereType<ConversationBlock>().singleWhere(
      (c) => c.id == 'c|r|f9',
    );
    expect(talk.id, 'c|r|f9');
    expect(talk.messageKey, 'r|f9', reason: 'mora no balão de quem puxou');
    expect(talk.ownBubble, isFalse);
    expect(talk.from.id, 'front');
    expect(talk.peers, ['back']);
    expect(talk.count, 4);
    expect(talk.summary, 'conversa com back · 4 mensagens');
    expect(talk.ongoing, isFalse);
    expect(talk.live, isNull);
    expect(talk.keys, {'p|b8', 'r|b8', 'p|b9', 'r|b9'});
    expect(talk.open, isTrue);
    final answer = talk.messages[1];
    expect(talk.messages.map((m) => m.id), [
      'cm|p|b8',
      'cm|r|b8',
      'cm|p|b9',
      'cm|r|b9',
    ]);
    expect(answer.key, 'r|b8');
    expect((answer.from, answer.to), ('back', 'front'));
    expect(answer.text, 'Lendo o diff.\nVolto já.');
    expect(answer.full, isTrue);
    expect(talk.messages.first.full, isFalse);
    expect(answer.at.toUtc().millisecondsSinceEpoch, 1063 * 1000);
  });

  test('só a entrega que fica de fora da troca diz para quem foi', () {
    final headers = blocks.whereType<HeaderBlock>();
    expect(headers.singleWhere((h) => h.to != null).id, 'h|q1');
    expect(headers.singleWhere((h) => h.id == 'h|q1').to, 'ops');
  });

  test('o prompt traz destinatário, hora, eco pendente e citação', () {
    final prompt = blocks.whereType<PromptBlock>().first;
    expect(prompt.id, 'p|u1');
    expect(prompt.text, 'faz');
    expect(prompt.to.address, 'deck/front');
    expect(prompt.to.isAgent, isTrue);
    expect(prompt.at.toUtc().millisecondsSinceEpoch, 1000 * 1000);
    expect(prompt.pending, isFalse);
    expect(prompt.quote, isNull);
    final pending = blocks.whereType<PromptBlock>().singleWhere(
      (p) => p.id == 'e|front|1030.0',
    );
    expect(pending.pending, isTrue);
    expect(pending.text, 'eco');
    expect(pending.images, 1);
    expect(pending.imagesLabel, 'imagem');
    expect(prompt.images, 0, reason: 'sem o campo, não há anexo');
  });

  test('o cabeçalho tem custo; "agora" é hora ausente', () {
    final headers = blocks.whereType<HeaderBlock>().toList();
    expect(headers.first.cost!.text, 'US\$ 20,00');
    expect(headers.first.cost!.detail, startsWith('Este turno:'));
    expect(headers.first.at, isNull);
    expect(headers.any((h) => h.cost == null && h.at != null), isTrue);
  });

  test('prosa vira parágrafos com trechos; código traz a linguagem', () {
    final prose = blocks.whereType<ProseBlock>().first;
    final paragraph = prose.blocks.single as MdParagraph;
    expect(paragraph.spans.single.plain, 'Vou olhar.');
    final code = blocks.whereType<CodeBlock>().first;
    expect(code.language, 'swift');
    expect(code.code, 'let a = 1');
  });

  test('o código chega em trechos coloridos pelo core, linha a linha', () {
    final code = blocks.whereType<CodeBlock>().first;
    final lines = code.lines!;
    expect(lines, hasLength(1));
    expect(lines.single.map((t) => (t.kind, t.text)).toList(), [
      ('keyword', 'let'),
      ('plain', ' a = '),
      ('number', '1'),
    ]);
    expect(
      lines.single.map((t) => t.text).join(),
      code.code,
      reason: 'os trechos reconstroem o código',
    );
  });

  test('a capa traz os arquivos que o trecho editou (decisão 94)', () {
    final group = blocks.whereType<GroupBlock>().firstWhere(
      (g) => g.id == 'g|u1|3',
    );
    expect(group.files, [(path: 'app/a.swift', added: 1, removed: 1)]);
    final other = blocks.whereType<GroupBlock>().firstWhere(
      (g) => g.id == 'g|u1|0',
    );
    expect(other.files, isEmpty, reason: 'omitido quando vazio');
  });

  test('o passo traz glifo, comando e se está aberto', () {
    final step = blocks.whereType<StepBlock>().first;
    expect(step.step.glyph, r'$');
    expect(step.step.text, 'Roda');
    expect(step.step.detail, 'swift test');
    expect(step.step.isExpandable, isTrue);
    expect(step.expanded, isTrue);
    expect(step.step.isError, isFalse);
  });

  test('a capa (resumo e lastStep), o diff, e nada de status no balão', () {
    final group = blocks.whereType<GroupBlock>().firstWhere(
      (g) => g.id == 'g|u1|0',
    );
    expect(group.count, 3);
    expect(group.summary, 'Executou 3 comandos');
    expect(group.lastStep, 'três');
    expect(group.level, GroupLevel.summary);
    final diff = blocks.whereType<DiffBlock>().first;
    expect(diff.file, 'a.swift');
    expect(diff.lines, ['@@ -1 +1 @@', '-a', '+b']);
    // Ao vivo, o que o agente faz é o "digitando" do fim da conversa, não
    // uma linha no balão (decisão 70).
    expect(blocks.whereType<StatusBlock>(), isEmpty);
  });

  test('a bolha é o conjunto de linhas com a mesma messageKey', () {
    // A primeira resposta: do cabeçalho até a linha que fecha a bolha.
    final start = blocks.indexWhere((b) => b.messageKey == 'r|u1');
    final end = blocks.indexWhere((b) => b.messageKey == 'r|u1' && b.last);
    final bubble = blocks.sublist(start, end + 1);
    expect(bubble.first.first, isTrue);
    expect(bubble.last.last, isTrue);
    expect(bubble.where((b) => b.first).length, 1);
    expect(bubble.where((b) => b.last).length, 1);
  });

  test('cada cenário do core: aplicar os ops à lista antiga dá a nova', () {
    final scenarios = fixture('diffs')['scenarios']! as List<Object?>;
    expect(scenarios, isNotEmpty);
    for (final raw in scenarios) {
      final scenario = raw! as Map<String, Object?>;
      final ops = [
        for (final op in scenario['ops']! as List<Object?>)
          BlockOp.fromMap(op! as Map<String, Object?>),
      ];
      final result = applyOps(blocksOf(scenario['old']), ops);
      final expected = blocksOf(scenario['new']);
      expect(
        result.map((b) => b.raw),
        expected.map((b) => b.raw),
        reason: '${scenario['name']}',
      );
    }
  });

  test('um evento do canal lê workbench, rev e ops', () {
    final update = ChatUpdate.fromMap({
      'topic': 'chat/w1',
      'workbench': 'w1',
      'rev': 7,
      'ops': [
        {'op': 'remove', 'id': 'b|u1|2'},
        {
          'op': 'insert',
          'index': 0,
          'block': {
            'id': 't|back',
            'message_key': 't|back',
            'kind': 'typing',
            'first': true,
            'last': true,
            'depth': 0,
            'from': {'id': 'back', 'address': 'deck/back', 'is_agent': true},
          },
        },
      ],
    });
    expect(update.workbench, 'w1');
    expect(update.rev, 7);
    expect(update.ops.first, isA<RemoveOp>());
    expect(update.ops.last, isA<InsertOp>());
  });

  test('as contas do passo saem do diff dele, como o core soma as da capa', () {
    const step = ChatStep(
      glyph: '±',
      text: 'cart.ts',
      diff: ['@@ -1,2 +1,3 @@', ' a', '-b', '+c', '+d'],
    );
    expect(step.diffCounts, (added: 2, removed: 1));
    expect(const ChatStep(glyph: '±', text: 'x').diffCounts, isNull);
  });
}
