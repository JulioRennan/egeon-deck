import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/commons/utils/markdown.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_block_view.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_palette.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/md_text.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_rooms.dart';
import 'package:egeon_deck/commons/widgets/eg/tooltip.dart';
import 'package:egeon_deck/features/chat/domain/entities/permission_request.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/permission_tray.dart';
import 'package:egeon_deck/features/node/card/domain/entities/card_activity.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';

const _c = EgeonColors.dark;

void main() {
  test(
    'o verbo da ferramenta sai em português; a desconhecida fica usar X',
    () {
      expect(toolVerb('Edit'), 'editar');
      expect(toolVerb('Write'), 'escrever');
      expect(toolVerb('Bash'), 'rodar');
      expect(toolVerb('Foo'), 'usar Foo');
    },
  );

  testWidgets(
    'nome de agente no texto fica na cor dele; só a palavra inteira',
    (tester) async {
      await tester.pumpWidget(egHost(const SizedBox(key: ValueKey('x'))));
      final context = tester.element(find.byKey(const ValueKey('x')));
      final spans = mdSpans(
        const [MdText('o revisor e os testes, revisores não')],
        base: const TextStyle(),
        colors: _c,
        plain: mentionPainter(context, const {'revisor', 'testes'}),
      );
      final parts = (spans.single as TextSpan).children!.cast<TextSpan>();
      Color? colorOf(String text) =>
          parts.firstWhere((s) => s.text == text).style?.color;
      expect(colorOf('revisor'), ChatPalette.ofId(context, 'revisor'));
      expect(colorOf('testes'), ChatPalette.ofId(context, 'testes'));
      expect(parts.any((s) => s.text == 'revisores'), isFalse);
    },
  );

  test(
    'sessão de comando: o prompt em accent, andamento muted, passou verde',
    () {
      expect(isShellSession(r'$ flutter test'), isTrue);
      expect(isShellSession('flutter test'), isFalse);
      final spans = shellSession(
        '\$ flutter test\n00:04 +18: a.dart\n00:05 +23: All tests passed!',
        _c,
      ).cast<TextSpan>();
      Color? colorOf(String text) =>
          spans.firstWhere((s) => s.text == text).style?.color;
      expect(spans.first.style?.color, _c.accent);
      expect(colorOf('00:04 +18: a.dart'), _c.textMuted);
      expect(colorOf('00:05 +23: All tests passed!'), _c.success);
    },
  );

  testWidgets('passo da capa aberta é o título, sem glifo tofu nem comando', (
    tester,
  ) async {
    ChatBlock step(String glyph, String text, {String? detail}) =>
        ChatBlock.fromMap({
          'id': 's',
          'message_key': 'm',
          'first': false,
          'last': false,
          'depth': 1,
          'kind': 'step',
          'from': {'id': 'a', 'address': 'd/a', 'is_agent': true},
          'expanded': false,
          'step': {'glyph': glyph, 'text': text, 'detail': detail},
        });
    await tester.pumpWidget(
      egHost(
        Column(
          children: [
            ChatBlockView(
              block: step('⇄', 'aresta d/a → d/b'),
              actions: ChatRowActions(
                onToggleStep: (_) {},
                onCycleGroup: (_) {},
                onQuote: (_) {},
              ),
            ),
            ChatBlockView(
              block: step(r'$', 'ls x', detail: '59 arquivos'),
              actions: ChatRowActions(
                onToggleStep: (_) {},
                onCycleGroup: (_) {},
                onQuote: (_) {},
              ),
            ),
          ],
        ),
      ),
    );
    expect(find.textContaining('⇄', findRichText: true), findsNothing);
    expect(
      find.textContaining('59 arquivos', findRichText: true),
      findsNothing,
      reason: 'o comando fica para quando abre',
    );
    expect(find.textContaining('aresta', findRichText: true), findsOneWidget);
    expect(find.text('ls x'), findsOneWidget);
  });

  testWidgets('a conversa diz o estado com os sinais do card da bancada', (
    tester,
  ) async {
    ChatParticipantInfo agent(String id, String activity) =>
        ChatParticipantInfo(
          id: id,
          address: 'd/$id',
          isAgent: true,
          activity: activity,
          tone: activity == 'waiting' ? ActivityTone.green : null,
        );
    await tester.pumpWidget(
      egHost(
        ChatRooms(
          participants: [
            agent('pronto', 'waiting'),
            agent('duvida', 'asking'),
            agent('fazendo', 'working'),
            agent('fundo', 'background'),
          ],
          blocks: const [],
          room: null,
          onOpen: (_) {},
        ),
      ),
    );
    Color? tone(String text) =>
        tester.widget<Text>(find.text(text)).style?.color;
    expect(tone('terminou'), _c.success, reason: 'verde, como no card');
    expect(tone('precisa de você'), _c.attention, reason: 'laranja');
    expect(find.text('trabalhando…'), findsOneWidget);
    expect(find.text('em segundo plano'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is EgIcon && w.icon == EgIcons.check),
      findsNothing,
      reason: 'sem o ✓ no canto do avatar',
    );
  });

  testWidgets(
    'comando longo: a dica traz o texto inteiro e o corte é só no fim',
    (tester) async {
      final long =
          'rm -rf build && flutter build macos --release && ${'x' * 200}\n'
          'echo pronto';
      await tester.pumpWidget(
        egHost(
          SizedBox(
            width: 520,
            child: PermissionTray(
              request: PermissionRequest(id: 'p', tool: 'Bash', summary: long),
              agentName: 'revisor',
              onAnswer: (_, _) {},
              onChoose: (_, _) {},
              onAnswerAll: (_, _) {},
            ),
          ),
        ),
      );
      final tip = tester.widget<Tooltip>(
        find.byKey(const ValueKey('permission-summary-tip')),
      );
      expect(tip.message, long, reason: 'sem a troca do \\n: o texto inteiro');
      final text = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('permission-summary-tip')),
          matching: find.byKey(const ValueKey('permission-summary')),
        ),
      );
      expect(text.maxLines, 3);
      expect(text.overflow, TextOverflow.ellipsis);
    },
  );
}
