import 'dart:io';
import 'dart:math' as math;

import 'package:egeon_deck/commons/widgets/preview_slot.dart';
import 'package:egeon_deck/features/home/presentation/widgets/bench_preview.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/presentation/page/files_scope.dart';
import 'package:egeon_deck/features/files/presentation/widgets/files_workbench.dart';
import 'package:egeon_deck/features/preview/presentation/widgets/markdown_preview.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/eg_host.dart';
import '../support/fake_files_repository.dart';
import '../support/files_fixtures.dart';
import '../support/inject_fakes.dart';

/// A régua de desempenho da prévia de markdown (rodada de 2026-12-15), sem
/// janela: o `docs/01-decisoes.md` (5 mil linhas, centenas de títulos) no
/// modo Arquivos, rolando pela roda do mouse. Imprime o tempo de quadro do
/// teste (build, layout e pintura, sem o raster da GPU), quantos parágrafos
/// estão montados e quem reconstrói num passo. O tempo só se lê; o que se
/// confere é que o documento inteiro não fica montado.
const path = 'docs/01-decisoes.md';
final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

String stats(List<Duration> times) {
  final us = [for (final t in times) t.inMicroseconds]..sort();
  double ms(int v) => v / 1000;
  final p50 = us[us.length ~/ 2];
  final p95 = us[math.min(us.length - 1, (us.length * 0.95).floor())];
  return 'p50 ${ms(p50).toStringAsFixed(2)} ms · p95 '
      '${ms(p95).toStringAsFixed(2)} ms · máx ${ms(us.last).toStringAsFixed(2)} ms';
}

void main() {
  testWidgets('01-decisoes.md: abrir, rolar e quem reconstrói', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final text = File('../docs/01-decisoes.md').readAsStringSync();
    final board = FilesBoard.fromMap(contractFilesEvent()..remove('topic'));
    final repo = FakeFilesRepository(
      board: board.withLayout(
        const EditorLayout().opening(EditorTab.preview(path)),
      ),
      files: {
        path: FileDocument.fromMap({
          ...contractFileEvent(text: text)..remove('topic'),
          'path': path,
          'language': 'markdown',
          'syntax': null,
        }),
      },
    );
    injectFakes(files: repo);

    final open = Stopwatch()..start();
    await tester.pumpWidget(
      egHost(
        size: const Size(1600, 900),
        const PreviewSlot(
          builder: benchPreviewView,
          child: FilesScope(
            workbenchId: '7f3c2a',
            full: true,
            child: Focus(autofocus: true, child: FilesWorkbench(full: true)),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump();
    open.stop();
    final preview = find.byType(MarkdownPreview);
    expect(preview, findsOneWidget);

    // Quantos parágrafos se medem num passo: o que a Column mede inteiro e a
    // lista preguiçosa só na tela.
    var laidOut = 0;
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    final center = tester.getCenter(preview) - const Offset(150, 0);
    await tester.sendEventToBinding(pointer.hover(center));
    final scrolling = <Duration>[];
    final rebuilt = <String, int>{};
    for (var i = 0; i < 80; i++) {
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 300)));
      if (i == 40) {
        debugOnRebuildDirtyWidget = (element, _) {
          final name = '${element.widget.runtimeType}';
          rebuilt[name] = (rebuilt[name] ?? 0) + 1;
        };
        laidOut = _paragraphs(tester);
      }
      final frame = Stopwatch()..start();
      await tester.pump();
      frame.stop();
      if (i == 40) {
        debugOnRebuildDirtyWidget = null;
      }
      scrolling.add(frame.elapsed);
    }

    final sorted = rebuilt.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // ignore: avoid_print
    print('''
── prévia de markdown, ${text.split('\n').length} linhas ──
abrir (3 quadros)            ${(open.elapsedMicroseconds / 1000).toStringAsFixed(2)} ms
rolar (quadro por passo)     ${stats(scrolling.sublist(5))}
parágrafos montados          $laidOut
reconstruídos num passo      ${sorted.take(8).map((e) => '${e.key}×${e.value}').join(', ')}
''');
    // O que não pode voltar: o documento inteiro montado (a Column antiga
    // tinha 7266 parágrafos deste arquivo; a lista, só os da tela).
    expect(laidOut, lessThan(1000));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
  }, variant: macOS);
}

/// Os parágrafos de texto montados na árvore (os medidos a cada layout).
int _paragraphs(WidgetTester tester) =>
    tester.allRenderObjects.whereType<RenderParagraph>().length;
