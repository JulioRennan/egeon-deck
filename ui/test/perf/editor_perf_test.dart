import 'dart:math' as math;

import 'package:egeon_deck/commons/utils/code_highlights.dart';
import 'package:egeon_deck/commons/widgets/code_editor.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/eg_host.dart';
import '../support/fake_files_repository.dart';
import '../support/files_fixtures.dart';
import '../support/inject_fakes.dart';

/// A régua de desempenho do editor (rodada de 2026-12-15), sem janela: um
/// arquivo de 10 mil linhas no modo Arquivos, digitando e rolando. Imprime o
/// tempo de quadro do teste (build, layout e pintura, sem o raster da GPU), o
/// custo dos trechos e quem reconstrói a cada tecla. O tempo só se lê; o que
/// se confere é o que reconstrói.
const lines = 10000;
const path = 'src/checkout/cart.ts';
final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

String bigText() => [
  for (var i = 0; i < lines; i++)
    '  const value$i = compute($i, "texto $i"); // nota $i',
].join('\n');

List<int> bigSpans(String text) {
  final spans = <int>[];
  final split = text.split('\n');
  for (var i = 0; i < split.length; i++) {
    final l = split[i];
    final name = l.indexOf('value');
    final call = l.indexOf('compute');
    final str = l.indexOf('"');
    final comment = l.indexOf('//');
    spans.addAll([
      i + 1, 2, 5, 1, //
      i + 1, name, call - 3 - name, 8,
      i + 1, call, 7, 6,
      i + 1, str, l.indexOf('"', str + 1) + 1 - str, 2,
      i + 1, comment, l.length - comment, 0,
    ]);
  }
  return spans;
}

String stats(List<Duration> times) {
  final us = [for (final t in times) t.inMicroseconds]..sort();
  double ms(int v) => v / 1000;
  final p50 = us[us.length ~/ 2];
  final p95 = us[math.min(us.length - 1, (us.length * 0.95).floor())];
  return 'p50 ${ms(p50).toStringAsFixed(2)} ms · p95 '
      '${ms(p95).toStringAsFixed(2)} ms · máx ${ms(us.last).toStringAsFixed(2)} ms';
}

/// O método de entrada de mentira: começa da janela do texto que o re_editor
/// deu a ele e, como o do sistema, segue sozinho a cada tecla.
class FakeIme {
  FakeIme(this.t) {
    final log = t.testTextInput.log;
    client =
        (log.lastWhere((c) => c.method == 'TextInput.setClient').arguments
                as List)[0]
            as int;
    final state =
        log.lastWhere((c) => c.method == 'TextInput.setEditingState').arguments
            as Map;
    window = state['text'] as String;
    caret = state['selectionExtent'] as int;
  }

  final WidgetTester t;
  late final int client;
  late String window;
  late int caret;

  Future<void> type(String char) async {
    final old = window;
    window = old.substring(0, caret) + char + old.substring(caret);
    await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .handlePlatformMessage(
          SystemChannels.textInput.name,
          SystemChannels.textInput.codec.encodeMethodCall(
            MethodCall(
              'TextInputClient.updateEditingStateWithDeltas',
              <Object?>[
                client,
                {
                  'deltas': [
                    {
                      'oldText': old,
                      'deltaText': char,
                      'deltaStart': caret,
                      'deltaEnd': caret,
                      'selectionBase': caret + char.length,
                      'selectionExtent': caret + char.length,
                      'selectionAffinity': 'TextAffinity.downstream',
                      'selectionIsDirectional': false,
                      'composingBase': -1,
                      'composingExtent': -1,
                    },
                  ],
                },
              ],
            ),
          ),
          (_) {},
        );
    caret += char.length;
  }
}

void main() {
  testWidgets('10 mil linhas: digitar, rolar, trechos e reconstruções', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final text = bigText();
    final spans = bigSpans(text);
    final board = FilesBoard.fromMap(contractFilesEvent()..remove('topic'));
    final repo = FakeFilesRepository(
      board: board.withLayout(board.layout.opening(path)),
      files: {
        path: FileDocument(
          path: path,
          text: text,
          version: '1',
          language: 'typescript',
          syntax: spans,
        ),
      },
    )..syntaxOf = bigSpans;
    injectFakes(files: repo);
    await tester.pumpWidget(
      egHost(
        size: const Size(1600, 900),
        const FilesScope(
          workbenchId: '7f3c2a',
          full: true,
          child: Focus(autofocus: true, child: FilesWorkbench(full: true)),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    final editor = find.byType(CodeEditorView);
    expect(editor, findsOneWidget);

    // Os trechos fora da tela: ler a lista do arquivo todo, levar a uma
    // tecla nova e pintar as linhas visíveis.
    final parse = Stopwatch()..start();
    late CodeHighlights parsed;
    for (var i = 0; i < 10; i++) {
      parsed = CodeHighlights.fromSpans(spans, text);
    }
    parse.stop();
    final edited = [...parsed.lines]..[5000] = '${parsed.lines[5000]}x';
    final carry = Stopwatch()..start();
    for (var i = 0; i < 100; i++) {
      parsed.carriedTo(edited);
    }
    carry.stop();
    final paint = Stopwatch()..start();
    for (var i = 0; i < 100; i++) {
      for (var l = 0; l < 45; l++) {
        highlightedLine(
          parsed.lines[l],
          parsed.runs(l),
          const TextStyle(),
          EgeonColors.dark,
        );
      }
    }
    paint.stop();

    // Digitar: cada tecla pelo método de entrada, como no app.
    await tester.tapAt(tester.getTopLeft(editor) + const Offset(300, 30));
    await tester.pump();
    final ime = FakeIme(tester);
    final rebuilt = <String, int>{};
    final typing = <Duration>[];
    final typingKey = <Duration>[];
    for (var i = 0; i < 40; i++) {
      if (i == 20) {
        debugOnRebuildDirtyWidget = (element, _) {
          final name = '${element.widget.runtimeType}';
          rebuilt[name] = (rebuilt[name] ?? 0) + 1;
        };
      }
      final key = Stopwatch()..start();
      await ime.type('x');
      key.stop();
      typingKey.add(key.elapsed);
      final frame = Stopwatch()..start();
      await tester.pump();
      frame.stop();
      if (i == 20) debugOnRebuildDirtyWidget = null;
      typing.add(frame.elapsed);
    }
    // A resposta do file_syntax depois da pausa: o quadro que repinta.
    final reply = Stopwatch()..start();
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    await tester.pump();
    reply.stop();

    // Digitar com pausa: cada tecla espera a resposta do file_syntax.
    final paused = <Duration>[];
    for (var i = 0; i < 10; i++) {
      await ime.type('y');
      await tester.pump();
      final frame = Stopwatch()..start();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      await tester.pump();
      frame.stop();
      paused.add(frame.elapsed);
    }
    final last = repo.syntaxAsked.last;

    // Rolar: roda do mouse sobre o código.
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    final center = tester.getCenter(editor);
    await tester.sendEventToBinding(pointer.hover(center));
    final scrolling = <Duration>[];
    final scrollRebuilt = <String, int>{};
    for (var i = 0; i < 60; i++) {
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 400)));
      if (i == 30) {
        debugOnRebuildDirtyWidget = (element, _) {
          final name = '${element.widget.runtimeType}';
          scrollRebuilt[name] = (scrollRebuilt[name] ?? 0) + 1;
        };
      }
      final frame = Stopwatch()..start();
      await tester.pump();
      frame.stop();
      if (i == 30) debugOnRebuildDirtyWidget = null;
      scrolling.add(frame.elapsed);
    }

    final sortedRebuilt = rebuilt.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // ignore: avoid_print
    print('''
── editor, $lines linhas, ${spans.length ~/ 4} trechos ──
digitar: entrega da tecla    ${stats(typingKey.sublist(5))}
digitar: quadro por tecla    ${stats(typing.sublist(5))}
rolar (quadro por passo)     ${stats(scrolling.sublist(5))}
resposta, 1ª (texto inteiro) ${(reply.elapsedMicroseconds / 1000).toStringAsFixed(2)} ms (3 quadros)
resposta por tecla com pausa ${stats(paused)} (3 quadros)
ler os trechos (arquivo)     ${(parse.elapsedMicroseconds / 10 / 1000).toStringAsFixed(2)} ms
levar os trechos (1 tecla)   ${(carry.elapsedMicroseconds / 100 / 1000).toStringAsFixed(3)} ms
pintar 45 linhas             ${(paint.elapsedMicroseconds / 100 / 1000).toStringAsFixed(3)} ms
texto no fim                 ${tester.widget<CodeEditorView>(editor).controller.text.length - text.length} caracteres a mais
file_syntax mandado          ${repo.syntaxAsked.length}× · por tecla com pausa: ${last.text == null ? '${last.edits.length} troca, ${last.edits.fold(0, (n, e) => n + e.text.length)} caracteres' : 'texto inteiro, ${last.text!.length} caracteres'}
reconstruídos numa tecla     ${sortedRebuilt.map((e) => '${e.key}×${e.value}').join(', ')}
reconstruídos num passo      ${scrollRebuilt.entries.map((e) => '${e.key}×${e.value}').join(', ')}
''');
    // O que não pode voltar: a tecla reconstruir o editor inteiro, e a pausa
    // mandar o arquivo todo de novo.
    expect(
      rebuilt.keys,
      isNot(anyOf(contains('FileEditor'), contains('_Crumb'))),
    );
    expect(last.text, isNull);
    expect(last.edits, hasLength(1));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: macOS);
}
