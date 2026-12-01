// ATENÇÃO: isto ABRE A JANELA do app na tela de quem roda. Só de propósito,
// com o usuário ciente. Não faz parte de `fvm flutter test`.
//
// Teste de carga: o app de verdade, com o binding de sempre, e um roteiro que
// corre por dentro dele — N terminais (EGEON_CARGA_N, padrão 20) escrevendo
// sem parar, como agentes em turno, medidos parados e depois com saída em
// cada zoom, do mais perto (poucos à vista) ao mais longe (todos, miúdos).
// O `flutter drive`
// não serve: o binding de teste pede um quadro novo depois de cada quadro, e
// a UI parada desenharia a 60 por segundo.
//
// Roda igual em qualquer versão da UI, para comparar uma com a outra:
//   scripts/carga/medir.sh <rótulo>
// O resultado sai em $EGEON_HOME/carga-<rótulo>.json, e o app fecha sozinho.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:egeon_deck/features/canvas/presentation/cubit/canvas_cubit.dart';
import 'package:egeon_deck/features/canvas/presentation/widgets/canvas_surface.dart';
import 'package:egeon_deck/main.dart' as app;
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

const _window = Duration(seconds: 20);
const _settle = Duration(seconds: 4);

/// Uma linha colorida a cada 20 ms, como um agente escrevendo.
const _load =
    r'clear; i=0; while true; do i=$((i+1)); '
    r'printf "\033[3%dm%06d\033[0m lorem ipsum dolor sit amet, consectetur '
    r'adipiscing elit, sed do eiusmod tempor %s\n" $((i%7+1)) $i "$(date +%T)"; '
    r'sleep 0.02; done';

final _home = Platform.environment['EGEON_HOME']!;
final _count = int.parse(Platform.environment['EGEON_CARGA_N'] ?? '20');

/// Zoom das cenas com saída: perto, 100%, o limite da decisão 57 e longe.
const _zooms = [2.0, 1.0, 0.5, 0.34, 0.25];

void main(List<String> args) {
  app.main(args);
  unawaited(_script());
}

Future<String> _socket(String method, String path, [String? body]) async {
  final process = await Process.start('curl', [
    '-s',
    '--unix-socket',
    '$_home/sock',
    '-X',
    method,
    if (body != null) ...['--data-binary', '@-'],
    'http://eg$path',
  ]);
  if (body != null) process.stdin.write(body);
  await process.stdin.close();
  final out = await process.stdout.transform(utf8.decoder).join();
  await process.exitCode;
  return out;
}

Future<List<String>> _terminals() async {
  try {
    final map = jsonDecode(await _socket('GET', '/terminals')) as Map;
    return [
      for (final t in map['terminals'] as List) (t as Map)['id'] as String,
    ];
  } on Object {
    return const [];
  }
}

CanvasCubit? _canvas() {
  CanvasCubit? found;
  void visit(Element e) {
    if (found != null) return;
    if (e.widget is CanvasSurface) {
      found = BlocProvider.of<CanvasCubit>(e);
      return;
    }
    e.visitChildren(visit);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) visit(root);
  return found;
}

/// CPU da UI pelo `top`, a cada 2 s (o `ps` dá a média da vida do processo).
Future<double> _cpu(Duration window) async {
  final result = await Process.run('top', [
    '-l',
    '${window.inSeconds ~/ 2 + 1}',
    '-s',
    '2',
    '-pid',
    '$pid',
    '-stats',
    'pid,cpu',
  ]);
  final values = [
    for (final line in (result.stdout as String).split('\n'))
      if (line.trim().startsWith('$pid '))
        double.tryParse(line.trim().split(RegExp(r'\s+'))[1]) ?? 0,
  ].skip(1).toList(); // a primeira amostra do top não tem intervalo
  return values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;
}

double _mb(String value, String unit) => switch (unit) {
  'KB' => double.parse(value) / 1024,
  'GB' => double.parse(value) * 1024,
  _ => double.parse(value),
};

/// Memória gráfica e total da UI, pelo `footprint`, em MB.
Future<Map<String, double>> _memory() async {
  final out = (await Process.run('footprint', ['$pid'])).stdout as String;
  var graphics = 0.0;
  for (final line in out.split('\n')) {
    final m = RegExp(r'^\s*([\d.]+)\s+(KB|MB|GB)\s').firstMatch(line);
    if (m != null && line.contains('graphics)')) {
      graphics += _mb(m.group(1)!, m.group(2)!);
    }
  }
  final phys = RegExp(r'phys_footprint:\s*([\d.]+)\s*(KB|MB|GB)')
      .firstMatch(out);
  return {
    'graficaMB': graphics,
    'totalMB': phys == null ? 0 : _mb(phys.group(1)!, phys.group(2)!),
  };
}

/// Uso da GPU do sistema inteiro: o macOS não separa por processo sem sudo.
Future<double?> _gpu() async {
  final out =
      (await Process.run('ioreg', [
            '-r',
            '-d',
            '1',
            '-c',
            'IOAccelerator',
          ])).stdout
          as String;
  final m = RegExp(r'"Device Utilization %"=(\d+)').firstMatch(out);
  return m == null ? null : double.parse(m.group(1)!);
}

Future<Map<String, Object>> _measure() async {
  final timings = <FrameTiming>[];
  void collect(List<FrameTiming> list) => timings.addAll(list);
  SchedulerBinding.instance.addTimingsCallback(collect);
  final cpu = _cpu(_window);
  final gpu = <double>[];
  final end = DateTime.now().add(_window);
  while (DateTime.now().isBefore(end)) {
    final g = await _gpu();
    if (g != null) gpu.add(g);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  final cpuAvg = await cpu;
  // Os tempos chegam em lote: espera o último.
  await Future<void>.delayed(const Duration(milliseconds: 300));
  SchedulerBinding.instance.removeTimingsCallback(collect);
  double avg(Iterable<Duration> d) => d.isEmpty
      ? 0
      : d.map((e) => e.inMicroseconds).reduce((a, b) => a + b) /
            d.length /
            1000;
  return {
    // Janela coberta ou fora da tela: o macOS para de pedir quadros e a cena
    // não mede nada. Fica marcado para não virar número.
    'janela': WidgetsBinding.instance.lifecycleState?.name ?? '?',
    'quadrosPorSegundo': timings.length / _window.inSeconds,
    'buildMsMedio': avg(timings.map((t) => t.buildDuration)),
    'rasterMsMedio': avg(timings.map((t) => t.rasterDuration)),
    'cpuUiPct': cpuAvg,
    'gpuSistemaPct': gpu.isEmpty
        ? -1
        : gpu.reduce((a, b) => a + b) / gpu.length,
    ...await _memory(),
  };
}

Future<void> _script() async {
  final label = Platform.environment['EGEON_CARGA_ROTULO'] ?? 'sem-rotulo';
  final log = File('$_home/carga-$label.log');
  void say(String s) =>
      log.writeAsStringSync('${DateTime.now()} $s\n', mode: FileMode.append);

  var terminals = <String>[];
  CanvasCubit? canvas;
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  while (terminals.length < _count || canvas == null) {
    if (DateTime.now().isAfter(deadline)) {
      say('só ${terminals.length} terminais; canvas: ${canvas != null}');
      exit(2);
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
    terminals = await _terminals();
    canvas = _canvas();
  }
  say('subiu: ${terminals.join(' ')}');
  final results = <String, Object>{};

  canvas.resetZoom();
  await Future<void>.delayed(_settle);
  results['1_parado_zoom100'] = await _measure();
  say('cena 1 ok');

  for (final t in terminals) {
    await _socket('POST', '/terminal/$t/input', '$_load\r');
  }
  await Future<void>.delayed(_settle);
  final peek = await _socket('GET', '/peek?target=carga%2Ft1&lines=5');
  results['cargaChegou'] = peek.contains('lorem');
  results['terminais'] = terminals.length;
  for (final (i, zoom) in _zooms.indexed) {
    canvas.pinchZoom(1, zoom, Offset.zero);
    await Future<void>.delayed(_settle);
    final view = canvas.state.viewport;
    final seen = view.origin & view.visible;
    final scene = await _measure();
    scene['zoomReal'] = view.zoom;
    scene['cardsAVista'] = canvas.state.cards
        .where((c) => seen.overlaps(c.frame))
        .length;
    results['${i + 2}_saida_zoom${(zoom * 100).round()}'] = scene;
    say('zoom $zoom ok');
  }

  for (final t in terminals) {
    await _socket('POST', '/terminal/$t/input', '\u0003');
  }
  File('$_home/carga-$label.json')
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
  say('fim');
  exit(0);
}
