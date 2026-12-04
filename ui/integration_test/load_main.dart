// ATENÇÃO: isto ABRE A JANELA do app na tela de quem roda. Só de propósito,
// com o usuário ciente. Não faz parte de `fvm flutter test`.
//
// Teste de carga: o app de verdade, com o binding de sempre, e um roteiro que
// corre por dentro dele — N terminais (EGEON_CARGA_N, padrão 20) escrevendo
// sem parar, como agentes em turno, medidos parados e depois com saída em
// cada zoom, do mais perto (poucos à vista) ao mais longe (todos, miúdos).
// Com mais de uma bancada (EGEON_CARGA_BANCADAS), N é o total, e as cenas
// olham a bancada aberta enquanto as outras escrevem por trás.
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
import 'package:egeon_deck/features/tabs/presentation/cubit/tabs_cubit.dart';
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

/// Para agentes: escrever sem ferramenta, sem parar por uns minutos.
const _task =
    'Sem usar nenhuma ferramenta, escreva quatro contos curtos, de umas 600 '
    'palavras cada, sobre um farol, um após o outro, sem perguntar nada.';

final _agents = Platform.environment['EGEON_CARGA_TIPO'] == 'agente';

/// Pasta de teste em /tmp, ou a do app dev (`scripts/carga/dev.sh`, para
/// acompanhar na tela). Nunca a do app em uso.
final String _home = () {
  final env = Platform.environment;
  final home =
      env['EGEON_HOME'] ??
      (env['EGEON_FLAVOR'] == 'dev' ? '${env['HOME']}/.egeon-next-dev' : '');
  if (!home.startsWith('/tmp/') && !home.endsWith('/.egeon-next-dev')) {
    stderr.writeln('carga: pasta $home recusada');
    exit(2);
  }
  return home;
}();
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

/// O primeiro elemento cujo widget passa em [test], lido por [read].
T? _find<T>(bool Function(Widget) test, T Function(Element) read) {
  T? found;
  void visit(Element e) {
    if (found != null) return;
    if (test(e.widget)) {
      found = read(e);
      return;
    }
    e.visitChildren(visit);
  }

  final root = WidgetsBinding.instance.rootElement;
  if (root != null) visit(root);
  return found;
}

CanvasCubit? _canvas() =>
    _find((w) => w is CanvasSurface, (e) => BlocProvider.of<CanvasCubit>(e));

// Lido de um descendente: o `of` procura nos ancestrais, não no próprio.
TabsCubit? _tabs() => _find(
  (w) => w is CanvasSurface,
  (e) => BlocProvider.of<TabsCubit>(e, listen: false),
);

/// O core que a UI lançou: o `egeon-app` de EGEON_APP_BIN.
Future<int?> _corePid() async {
  // Sem EGEON_APP_BIN, o core que vem dentro do bundle.
  final bin =
      Platform.environment['EGEON_APP_BIN'] ??
      '${File(Platform.resolvedExecutable).parent.path}/egeon-app';
  final out =
      (await Process.run('ps', ['-axo', 'pid=,command='])).stdout as String;
  for (final line in out.split('\n')) {
    final l = line.trim();
    // Começa pelo binário: o roteiro que nos lançou também o cita nos argumentos.
    final at = l.indexOf(' ');
    if (at > 0 && l.substring(at + 1).startsWith(bin)) {
      return int.tryParse(l.substring(0, at));
    }
  }
  return null;
}

/// CPU por thread (nome → % de um núcleo) e total, lido de /proc: o `top` do
/// macOS não existe aqui, e o que interessa no Linux é qual thread gasta.
Future<Map<String, Object>> _cpuLinux(Duration window, int pid) async {
  Map<int, (String, int)> sample() {
    final out = <int, (String, int)>{};
    final tasks = Directory('/proc/$pid/task');
    if (!tasks.existsSync()) return out;
    for (final t in tasks.listSync()) {
      try {
        final stat = File('${t.path}/stat').readAsStringSync();
        final close = stat.lastIndexOf(')');
        final name = stat.substring(stat.indexOf('(') + 1, close);
        final f = stat.substring(close + 2).split(' ');
        // utime e stime: campos 14 e 15, que aqui começam em 11 e 12.
        out[int.parse(t.path.split('/').last)] = (
          name,
          int.parse(f[11]) + int.parse(f[12]),
        );
      } on Object {
        // a thread acabou entre o list e o read
      }
    }
    return out;
  }

  final ticks = int.parse(
    ((await Process.run('getconf', ['CLK_TCK'])).stdout as String).trim(),
  );
  final before = sample();
  final t0 = DateTime.now();
  await Future<void>.delayed(window);
  final after = sample();
  final secs = DateTime.now().difference(t0).inMicroseconds / 1e6;
  final byName = <String, double>{};
  var total = 0.0;
  after.forEach((tid, v) {
    final delta = v.$2 - (before[tid]?.$2 ?? 0);
    final pct = delta / ticks / secs * 100;
    total += pct;
    byName[v.$1] = (byName[v.$1] ?? 0) + pct;
  });
  final top = byName.entries.where((e) => e.value >= 0.5).toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return {
    'total': total,
    'threads': {for (final e in top.take(8)) e.key: e.value},
  };
}

/// CPU de um processo pelo `top`, a cada 2 s (o `ps` dá a média da vida dele).
Future<double> _cpu(Duration window, int pid) async {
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
  if (Platform.isLinux) {
    final status = File('/proc/$pid/status').readAsStringSync();
    final rss = RegExp(r'VmRSS:\s*(\d+)').firstMatch(status);
    return {
      'graficaMB': -1,
      'totalMB': rss == null ? 0 : int.parse(rss.group(1)!) / 1024,
    };
  }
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
  if (Platform.isLinux) return null;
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
  final linux = Platform.isLinux;
  final cpuLinux = linux ? _cpuLinux(_window, pid) : null;
  final cpu = linux ? Future.value(0.0) : _cpu(_window, pid);
  final core = await _corePid();
  final coreCpu = core == null
      ? Future.value(-1.0)
      : linux
      ? _cpuLinux(_window, core).then((m) => m['total']! as double)
      : _cpu(_window, core);
  final gpu = <double>[];
  final end = DateTime.now().add(_window);
  while (DateTime.now().isBefore(end)) {
    final g = await _gpu();
    if (g != null) gpu.add(g);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  final cpuAvg = await cpu;
  final perThread = await cpuLinux;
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
    'view': () {
      final v = PlatformDispatcher.instance.views.first;
      return '${v.physicalSize.width.round()}x${v.physicalSize.height.round()}'
          '@${v.devicePixelRatio}';
    }(),
    'quadrosPorSegundo': timings.length / _window.inSeconds,
    'buildMsMedio': avg(timings.map((t) => t.buildDuration)),
    'rasterMsMedio': avg(timings.map((t) => t.rasterDuration)),
    'cpuUiPct': perThread?['total'] ?? cpuAvg,
    if (perThread != null) 'cpuUiThreads': perThread['threads']!,
    'cpuCorePct': await coreCpu,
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

  Future<void> wait(int seconds) =>
      Future<void>.delayed(Duration(seconds: seconds));
  final results = <String, Object>{};

  var deadline = DateTime.now().add(const Duration(seconds: 60));
  while (_tabs() == null || _canvas() == null) {
    if (DateTime.now().isAfter(deadline)) {
      say('sem abas ou sem canvas');
      exit(2);
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
  final tabs = _tabs()!;
  // As bancadas da carga pelos ids do roteiro de montagem: as abas só listam
  // as que já subiram, e no app dev há também as suas.
  final benches = int.parse(
    Platform.environment['EGEON_CARGA_BANCADAS'] ?? '1',
  );
  final ids = [for (var b = 0; b < benches; b++) 'c4a9a00$b'];

  /// Os terminais da bancada [bench] (o id deles começa pelo dela).
  Future<List<String>> upIn(String bench) async {
    final end = DateTime.now().add(const Duration(seconds: 60));
    while (true) {
      final mine = [
        for (final t in await _terminals())
          if (t.startsWith('$bench.')) t,
      ];
      if (mine.length >= _count ~/ ids.length) return mine;
      if (DateTime.now().isAfter(end)) {
        say('$bench: só ${mine.length} terminais');
        exit(2);
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  tabs.select(ids.first);
  await wait(3);
  final first = await upIn(ids.first);
  _canvas()!.resetZoom();
  await Future<void>.delayed(_settle);
  results['1_parado_zoom100'] = await _measure();
  say('cena 1 ok');

  // Arrastando o canvas sem parar, como a mão no trackpad: vai e volta a
  // 600 px por segundo, um passo por quadro de 120 Hz.
  var step = 0;
  final pan = Timer.periodic(const Duration(microseconds: 8333), (_) {
    final dx = (step++ ~/ 240).isEven ? 5.0 : -5.0;
    _canvas()?.scroll(Offset(dx, 0));
  });
  await Future<void>.delayed(const Duration(seconds: 1));
  results['1b_arrastando_zoom100'] = await _measure();
  pan.cancel();
  await Future<void>.delayed(_settle);
  say('cena arrastando ok');

  // Como um usuário: abre uma bancada (os terminais dela só sobem aí), dá a
  // tarefa a um terminal por vez, e só então passa à próxima.
  final terminals = <String>[];
  for (final bench in ids) {
    if (bench != ids.first) {
      tabs.select(bench);
      await wait(3);
    }
    final mine = bench == ids.first ? first : await upIn(bench);
    if (_agents) await wait(12); // o Claude Code subindo
    for (final t in mine) {
      if (_agents) {
        // O Claude Code pergunta se confia na pasta nova: Enter aceita, e
        // num prompt vazio não faz nada.
        await _socket('POST', '/terminal/$t/input', '\r');
        await wait(1);
        await _socket('POST', '/terminal/$t/input', _task);
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await _socket('POST', '/terminal/$t/input', '\r');
        await wait(3);
      } else {
        await _socket('POST', '/terminal/$t/input', '$_load\r');
        await wait(1);
      }
    }
    terminals.addAll(mine);
    say('$bench: ${mine.length} trabalhando');
  }
  tabs.select(ids.first);
  await wait(3);
  final canvas = _canvas()!;
  await Future<void>.delayed(_settle);
  final peek = await _socket('GET', '/peek?target=carga%2Ft1&lines=40');
  say('peek t1: $peek');
  results['cargaChegou'] = _agents
      ? peek.contains('arol')
      : peek.contains('lorem');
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

  if (!_agents) {
    for (final t in terminals) {
      await _socket('POST', '/terminal/$t/input', '\u0003');
    }
  }
  File('$_home/carga-$label.json')
      .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
  say('fim');
  exit(0);
}
