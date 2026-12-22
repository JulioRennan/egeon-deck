import 'package:egeon_deck/commons/utils/code_highlights.dart';
import 'package:egeon_deck/commons/widgets/code_editor.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart' as re;

import '../../support/eg_host.dart';

/// O embrulho do re_editor: o texto chega pelo método de entrada em deltas
/// (tecla morta do macOS), a revisão só muda com o texto e o somente leitura
/// não aceita nada.
final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

int _client(WidgetTester t) {
  final call = t.testTextInput.log.lastWhere(
    (c) => c.method == 'TextInput.setClient',
  );
  return (call.arguments as List)[0] as int;
}

Future<void> _delta(
  WidgetTester t,
  String old,
  String text,
  int start,
  int end,
  int caret, {
  int composingStart = -1,
  int composingEnd = -1,
}) async {
  await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .handlePlatformMessage(
        SystemChannels.textInput.name,
        SystemChannels.textInput.codec.encodeMethodCall(
          MethodCall('TextInputClient.updateEditingStateWithDeltas', <Object?>[
            _client(t),
            {
              'deltas': [
                {
                  'oldText': old,
                  'deltaText': text,
                  'deltaStart': start,
                  'deltaEnd': end,
                  'selectionBase': caret,
                  'selectionExtent': caret,
                  'selectionAffinity': 'TextAffinity.downstream',
                  'selectionIsDirectional': false,
                  'composingBase': composingStart,
                  'composingExtent': composingEnd,
                },
              ],
            },
          ]),
        ),
        (_) {},
      );
  await t.pump();
}

Future<void> _mount(
  WidgetTester tester,
  CodeEditorController controller, {
  bool readOnly = false,
}) async {
  final focus = FocusNode();
  addTearDown(focus.dispose);
  await tester.pumpWidget(
    egHost(
      CodeEditorView(
        controller: controller,
        language: 'typescript',
        readOnly: readOnly,
        focusNode: focus,
        barColor: (line) => line == 1 ? const Color(0x00000000) : null,
      ),
    ),
  );
  focus.requestFocus();
  await tester.pump();
  controller.selectLines((from: 1, to: 1));
  await tester.pump();
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
}

void main() {
  testWidgets('tecla morta: ´ + a vira á', (tester) async {
    final controller = CodeEditorController('x');
    addTearDown(controller.dispose);
    await _mount(tester, controller);
    controller.revealLine(1);
    await tester.pump();
    final before = controller.textRevision;
    await _delta(
      tester,
      controller.text,
      '´',
      1,
      1,
      2,
      composingStart: 1,
      composingEnd: 2,
    );
    await _delta(tester, controller.text, 'á', 1, 2, 2);
    expect(controller.text.endsWith('á'), isTrue, reason: controller.text);
    expect(controller.textRevision, greaterThan(before));
    await _unmount(tester);
  }, variant: macOS);

  testWidgets('somente leitura não muda o texto', (tester) async {
    final controller = CodeEditorController('x');
    addTearDown(controller.dispose);
    await _mount(tester, controller, readOnly: true);
    final hasClient = tester.testTextInput.log.any(
      (c) => c.method == 'TextInput.setClient',
    );
    if (hasClient) await _delta(tester, 'x', 'y', 1, 1, 2);
    expect(controller.text, 'x');
    await _unmount(tester);
  }, variant: macOS);

  test('CRLF fica CRLF e a troca de fora mantém a linha', () {
    final controller = CodeEditorController('a\r\nb\r\nc');
    addTearDown(controller.dispose);
    expect(controller.text, 'a\r\nb\r\nc');
    controller.selectLines((from: 3, to: 3));
    controller.replaceText('a\r\nb\r\nc\r\nd');
    expect(controller.cursor.line, 3);
  });

  group('as cores do core Rust (decisão 96)', () {
    const c = EgeonColors.dark;
    const base = TextStyle(fontSize: 13);

    test('cada trecho na cor do tipo; o resto, texto comum', () {
      final span = highlightedLine(
        'let a = "x";',
        const [
          (column: 0, length: 3, token: CodeToken.keyword),
          (column: 4, length: 1, token: CodeToken.variable),
          (column: 8, length: 3, token: CodeToken.string),
        ],
        base,
        c,
      );
      expect(span.toPlainText(), 'let a = "x";');
      expect(span.style, base);
      final parts = [
        for (final child in span.children!.cast<TextSpan>())
          (child.text, child.style?.color),
      ];
      expect(parts, [
        ('let', c.synKeyword),
        (' ', null),
        ('a', c.synVariable),
        (' = ', null),
        ('"x"', c.synString),
        (';', null),
      ]);
    });

    test('trecho que passa do fim da linha é cortado; sem trecho, a linha '
        'inteira', () {
      final span = highlightedLine(
        'ab',
        const [(column: 1, length: 9, token: CodeToken.number)],
        base,
        c,
      );
      expect(span.toPlainText(), 'ab');
      expect((span.children!.last as TextSpan).text, 'b');
      expect(highlightedLine('ab', const [], base, c).text, 'ab');
    });

    test('um token por tipo da tabela, comentário em itálico', () {
      final colors = {
        for (final t in CodeToken.values) t: tokenStyle(c, t).color,
      };
      expect(colors.values, everyElement(isNotNull));
      expect(colors[CodeToken.comment], c.synComment);
      expect(colors[CodeToken.punctuation], c.synPunct);
      expect(colors[CodeToken.label], c.synLabel);
      expect(tokenStyle(c, CodeToken.comment).fontStyle, FontStyle.italic);
    });

    testWidgets('com cores do core o realce local desliga, e digitar leva as '
        'cores das linhas que não mudaram', (tester) async {
      final controller = CodeEditorController('fn a\nfn b');
      addTearDown(controller.dispose);
      final colors = CodeHighlights.fromSpans([
        1,
        0,
        2,
        1,
        2,
        0,
        2,
        1,
      ], 'fn a\nfn b');
      await tester.pumpWidget(
        egHost(CodeEditorView(controller: controller, language: 'rust')),
      );
      re.CodeHighlightTheme? theme() => tester
          .widget<re.CodeEditor>(find.byType(re.CodeEditor))
          .style
          ?.codeTheme;
      expect(theme(), isNotNull, reason: 'sem cores do core: highlight.js');

      await tester.pumpWidget(
        egHost(
          CodeEditorView(
            controller: controller,
            language: 'rust',
            highlights: colors,
          ),
        ),
      );
      await tester.pump();
      expect(theme(), isNull);
      expect(controller.highlights!.runs(1).single.token, CodeToken.keyword);

      controller.replaceText('// novo\nfn a\nfn b');
      expect(controller.highlights!.lines, ['// novo', 'fn a', 'fn b']);
      expect(controller.highlights!.runs(0), isEmpty);
      expect(controller.highlights!.runs(2).single.token, CodeToken.keyword);
      await _unmount(tester);
    });

    testWidgets('a cada tecla, nenhuma linha com cor fica sem cor antes da '
        'resposta do core', (tester) async {
      const text = 'let total = 1;\n// fim';
      final controller = CodeEditorController(text);
      addTearDown(controller.dispose);
      final colors = CodeHighlights.fromSpans([
        1, 0, 3, 1, // let
        1, 4, 5, 8, // total
        1, 10, 1, 14, // =
        1, 12, 1, 4, // 1
        1, 13, 1, 15, // ;
        2, 0, 6, 0, // // fim
      ], text);
      final focus = FocusNode();
      addTearDown(focus.dispose);
      await tester.pumpWidget(
        egHost(
          CodeEditorView(
            controller: controller,
            language: 'rust',
            focusNode: focus,
            highlights: colors,
          ),
        ),
      );
      focus.requestFocus();
      await tester.pump();
      controller.revealLine(1);
      await tester.pump();

      int colored() {
        final h = controller.highlights!;
        var n = 0;
        for (var l = 0; l < h.lines.length; l++) {
          for (final r in h.runs(l)) {
            n += r.length;
          }
        }
        return n;
      }

      Future<void> key(String line, String typed, int start, int end) async {
        final before = colored();
        final linesBefore = [
          for (var l = 0; l < controller.lines.length; l++)
            if (controller.highlights!.runs(l).isNotEmpty) l,
        ];
        await _delta(tester, line, typed, start, end, start + typed.length);
        final h = controller.highlights!;
        expect(h.lines, controller.lines, reason: 'levadas na mesma tecla');
        expect(
          colored(),
          greaterThanOrEqualTo(before - (end - start)),
          reason: controller.text,
        );
        for (final l in linesBefore) {
          if (typed.contains('\n') && l > 0) continue;
          expect(h.runs(l), isNotEmpty, reason: 'linha ${l + 1}: ${h.lines}');
        }
      }

      await key('let total = 1;', 'X', 7, 7);
      expect(controller.lines.first, 'let totXal = 1;');
      expect(controller.highlights!.runs(0)[1].length, 6, reason: 'cresce');
      await key('let totXal = 1;', '2', 14, 14);
      expect(controller.highlights!.runs(0)[3].length, 2);
      await key('let totXal = 12;', '', 7, 8);
      expect(controller.lines.first, 'let total = 12;');
      await key('let total = 12;', '\n', 7, 7);
      expect(controller.lines, ['let tot', 'al = 12;', '// fim']);
      expect(controller.highlights!.runs(0).last, (
        column: 4,
        length: 3,
        token: CodeToken.variable,
      ));
      expect(controller.highlights!.runs(1), hasLength(4));
      expect(controller.highlights!.runs(1).first.length, 2);
      expect(controller.highlights!.runs(2).single.token, CodeToken.comment);
      await _unmount(tester);
    }, variant: macOS);
  });
}
