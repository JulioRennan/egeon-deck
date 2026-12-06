// ATENÇÃO: este teste ABRE A JANELA do app na tela de quem roda e GASTA tokens
// da conta do `agy`. Não faz parte de `fvm flutter test`: só por
// scripts/e2e/agy.sh, de propósito e com o usuário ciente.
//
// A tela do nó Antigravity ponta a ponta: o app, o egeon-app e o `agy acp`
// de verdade, numa pasta temporária (EGEON_HOME) e com HOME temporário.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:egeon_deck/commons/widgets/eg/tooltip.dart' as eg;
import 'package:egeon_deck/features/chat/presentation/widgets/completion_menu.dart';
import 'package:egeon_deck/main.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

final _home = Platform.environment['EGEON_E2E_HOME'] ?? '/tmp/egagy';

String _text(WidgetTester tester) => [
  for (final r in tester.widgetList<RichText>(find.byType(RichText)))
    r.text.toPlainText(),
].join('\n');

Future<void> _until(
  WidgetTester tester,
  bool Function() ok, {
  required String reason,
  int seconds = 60,
}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) {
      await _shot(tester, 'falha-${reason.hashCode.abs()}');
      fail('$reason não ocorreu em ${seconds}s. Tela:\n${_text(tester)}');
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();
  }
}

Future<void> _shot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    final layer = tester.binding.renderViews.first.debugLayer;
    if (layer is! OffsetLayer) return;
    final size = tester.view.physicalSize;
    final image = await layer.toImage(Offset.zero & size);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) return;
    File('$_home/shots/$name.png').writeAsBytesSync(bytes.buffer.asUint8List());
  });
}

Future<void> _say(WidgetTester tester, String text) async {
  await tester.tap(find.byType(EditableText).first);
  await tester.pump();
  tester.testTextInput.enterText(text);
  await tester.pump();
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pump();
}

bool _tooltip(WidgetTester tester, String part) => tester
    .widgetList<eg.Tooltip>(find.byType(eg.Tooltip))
    .any((t) => t.message.contains(part));

/// O pid do `agy acp` deste teste: o processo cujo ambiente tem o EGEON_HOME
/// da pasta temporária.
int? _agyPid() {
  for (final dir in Directory('/proc').listSync()) {
    final pid = int.tryParse(dir.path.split('/').last);
    if (pid == null) continue;
    try {
      final args = File('${dir.path}/cmdline').readAsStringSync().split('\x00');
      if (args.length < 3 ||
          !args[args.length - 3].endsWith('agy') ||
          args[args.length - 2] != 'acp') {
        continue;
      }
      if (File('${dir.path}/environ')
          .readAsStringSync()
          .contains('EGEON_HOME=$_home/egeon')) {
        return pid;
      }
    } on Object {
      continue;
    }
  }
  return null;
}

bool _alive(int pid) => Directory('/proc/$pid').existsSync();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a tela do nó Antigravity, ponta a ponta', (tester) async {
    final app = createEgeonDeckApp(Platform.environment);
    addTearDown(() => tester.runAsync(app.connection.close));
    await tester.pumpWidget(app);
    final report = StringBuffer();
    void ok(String item) {
      report.writeln('PASSOU $item');
      stdout.writeln('E2E PASSOU $item');
    }

    // 1) o chat abre e responde a um prompt.
    await _until(
      tester,
      () => find.byType(EditableText).evaluate().isNotEmpty,
      reason: 'composer do nó',
      seconds: 90,
    );
    await _shot(tester, '1a-chat-aberto');
    await _say(tester, 'Responda só com o número: quanto é 17 vezes 3?');
    await _until(
      tester,
      () => _text(tester).contains('51'),
      reason: 'resposta do agy (51)',
      seconds: 120,
    );
    await _shot(tester, '1b-resposta');
    ok('1 chat abre e responde');

    // 2) cabeçalho: famílias, níveis e o tooltip do esforço.
    await _until(
      tester,
      () => _tooltip(tester, 'vale já, na mesma conversa'),
      reason: 'tooltip do esforço "vale já"',
    );
    await tester.tap(find.byKey(const ValueKey('model-picker')).first);
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, '2a-menu-de-modelos');
    report.writeln('menu de modelos:\n${_text(tester)}');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump(const Duration(milliseconds: 300));
    ok('2 cabeçalho e tooltip do esforço');

    // 3) trocar o esforço, o agy continua o mesmo processo.
    final before = _agyPid();
    expect(before, isNotNull, reason: 'achou o pid do agy acp');
    String effort() => tester
        .widget<Text>(find.byKey(const ValueKey('effort-label')).first)
        .data!;
    final was = effort();
    await tester.tap(find.byKey(const ValueKey('effort-picker')).first);
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, '3a-popover-esforco');
    final options = find.descendant(
      of: find.byType(Overlay),
      matching: find.byType(Text),
    );
    final labels = [
      for (final t in tester.widgetList<Text>(options)) t.data ?? '',
    ];
    report.writeln('popover do esforço: $labels (em uso: $was)');
    // Os níveis são rótulos curtos depois de "Esforço" e "automático".
    final candidates = [
      'baixo',
      'médio',
      'alto',
      'extra alto',
    ].where((l) => labels.contains(l) && l != was.toLowerCase());
    expect(candidates, isNotEmpty, reason: 'um nível diferente do atual');
    await tester.tap(find.text(candidates.first).last);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 3)),
    );
    await tester.pump();
    await _shot(tester, '3b-esforco-trocado');
    final after = _agyPid();
    expect(after, before, reason: 'o pid do agy não mudou');
    expect(_alive(before!), isTrue);
    ok('3 trocar o esforço sem reiniciar (pid $before)');

    // 3b) o seletor de modo: troca sem reiniciar, e a descrição vem do agy.
    String mode() => tester
        .widget<Text>(find.byKey(const ValueKey('mode-label')).first)
        .data!;
    await _until(
      tester,
      () => find.byKey(const ValueKey('mode-picker')).evaluate().isNotEmpty,
      reason: 'seletor de modo no card',
      seconds: 30,
    );
    final modeWas = mode();
    await tester.tap(find.byKey(const ValueKey('mode-picker')).first);
    await tester.pump(const Duration(milliseconds: 400));
    await _shot(tester, '3c-menu-de-modo');
    final modeLabels = [
      for (final t in tester.widgetList<Text>(
        find.descendant(of: find.byType(Overlay), matching: find.byType(Text)),
      ))
        t.data ?? '',
    ];
    report.writeln('menu de modo: $modeLabels (em uso: $modeWas)');
    final nextMode = [
      'Plan',
      'Accept edits',
      'Default',
    ].where((l) => modeLabels.contains(l) && l != modeWas).first;
    await tester.tap(find.text(nextMode).last);
    await tester.pump(const Duration(milliseconds: 400));
    await _until(
      tester,
      () => mode() == nextMode,
      reason: 'modo $nextMode confirmado pelo agy',
      seconds: 30,
    );
    await _shot(tester, '3d-modo-trocado');
    expect(_agyPid(), before, reason: 'trocar o modo não reinicia o agy');
    ok('3b trocar o modo $modeWas → $nextMode sem reiniciar');
    // Volta ao modo padrão: os passos 6 e 7 esperam o pedido de permissão.
    await tester.tap(find.byKey(const ValueKey('mode-picker')).first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text(modeWas).last);
    await tester.pump(const Duration(milliseconds: 400));
    await _until(
      tester,
      () => mode() == modeWas,
      reason: 'volta ao modo $modeWas',
      seconds: 30,
    );

    // 4) medidor de contexto com número > 0.
    await _until(tester, () {
      final t = tester.widgetList<Text>(
        find.byKey(const ValueKey('context-pct')),
      );
      return t.any((w) => (w.data ?? '—') != '—' && w.data != '0%');
    }, reason: 'medidor de contexto > 0');
    await _shot(tester, '4-contexto');
    ok('4 medidor de contexto');

    // 5) "/" lista os comandos; /compact gera "Conversa compactada".
    await tester.tap(find.byType(EditableText).first);
    tester.testTextInput.enterText('/');
    await tester.pump();
    await _until(
      tester,
      () => find.byType(CompletionMenu).evaluate().isNotEmpty,
      reason: 'menu de comandos',
      seconds: 20,
    );
    await tester.pump(const Duration(milliseconds: 300));
    await _shot(tester, '5a-barra');
    report.writeln('menu da barra:\n${_text(tester)}');
    expect(_text(tester), contains('COMANDOS DE AGY'));
    expect(_text(tester), contains('Compact the conversation now'));
    tester.testTextInput.enterText('');
    await tester.pump();
    await _say(tester, '/compact');
    // Com o menu de comandos aberto o primeiro Enter completa o comando; o
    // segundo manda.
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    var compacted = true;
    try {
      await _until(
        tester,
        () =>
            _text(tester).contains('Conversa compactada') ||
            _text(tester).contains('Compactou a conversa'),
        reason: '"Conversa compactada"',
        seconds: 60,
      );
    } on TestFailure {
      compacted = false;
    }
    await _shot(tester, '5b-compactada');
    if (compacted) {
      ok('5 barra e /compact');
    } else {
      fail('/compact não gerou "Conversa compactada"/"Compactou a conversa"');
    }

    // 6) permissão de um comando comum: bandeja, aprovar, o turno segue.
    await _say(
      tester,
      r'Use a ferramenta de rodar comando para executar exatamente: '
      r'echo $((6*7))e2e . Depois diga o que saiu.',
    );
    await _until(
      tester,
      () => find.byKey(const ValueKey('permission-tray')).evaluate().isNotEmpty,
      reason: 'bandeja de permissão',
      seconds: 120,
    );
    await _shot(tester, '6a-permissao');
    expect(find.byKey(const ValueKey('permission-always')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('permission-allow')));
    await tester.pump();
    await _until(
      tester,
      () => _text(tester).contains('42e2e'),
      reason: 'saída do comando (42e2e)',
      seconds: 120,
    );
    await _shot(tester, '6b-aprovado');
    ok('6 permissão aprovada e turno seguiu');

    // 7) `egeon trace` de dentro do agy passa sem bandeja.
    // A forma que o manual do agente ensina: heredoc, que a regra do core
    // reconhece como comando do próprio Egeon.
    await _say(
      tester,
      "Rode no shell exatamente este comando de 3 linhas, sem alterar nada:\n"
      "egeon trace <<'MB'\npedido: e2e-agy-trace\nMB\nDepois diga ok.",
    );
    var tray = false;
    final traces = Directory('$_home/egeon');
    bool traced() =>
        traces.existsSync() &&
        traces
            .listSync(recursive: true)
            .whereType<File>()
            .any(
              (f) =>
                  f.path.endsWith('trace.md') &&
                  f.readAsStringSync().contains('e2e-agy-trace'),
            );
    await _until(
      tester,
      () {
        tray |= find
            .byKey(const ValueKey('permission-tray'))
            .evaluate()
            .isNotEmpty;
        return traced() || tray;
      },
      reason: 'trace gravado ou bandeja',
      seconds: 120,
    );
    await _shot(tester, '7-trace');
    expect(tray, isFalse, reason: 'egeon trace não deve abrir bandeja');
    expect(traced(), isTrue);
    ok('7 egeon trace sem bandeja');

    File('$_home/relatorio.txt').writeAsStringSync(report.toString());
  }, timeout: const Timeout(Duration(minutes: 15)));
}
