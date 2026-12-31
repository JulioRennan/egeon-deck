import '../../../../commons/utils/wire.dart';

/// Quando a rotina roda.
sealed class DuoWhen {
  const DuoWhen();

  static DuoWhen fromMap(Object? raw) {
    final map = raw is Map<String, Object?> ? raw : const <String, Object?>{};
    final kind = map['kind'];
    if (kind == 'every') return DuoEvery(map['minutes'] as int? ?? 60);
    return DuoAt(
      DuoDays.values.firstWhere(
        (d) => d.name == kind,
        orElse: () => DuoDays.daily,
      ),
      map['at'] as String? ?? '08:00',
    );
  }

  Map<String, Object?> toMap();
}

enum DuoDays { daily, weekdays, mondays }

/// Numa hora marcada.
class DuoAt extends DuoWhen {
  const DuoAt(this.days, this.time);

  final DuoDays days;

  /// "08:00".
  final String time;

  @override
  Map<String, Object?> toMap() => {'kind': days.name, 'at': time};
}

/// De tempos em tempos.
class DuoEvery extends DuoWhen {
  const DuoEvery(this.minutes);

  final int minutes;

  @override
  Map<String, Object?> toMap() => {'kind': 'every', 'minutes': minutes};
}

/// O que a rotina pode ler.
enum DuoSource {
  workbenches('workbenches'),
  issuesAndPrs('issues_and_prs');

  const DuoSource(this.wire);

  final String wire;
}

/// O que ela faz quando acha algo.
enum DuoOnFind {
  tell('tell'),
  suggest('suggest'),
  openTask('open_task');

  const DuoOnFind(this.wire);

  final String wire;

  static DuoOnFind fromWire(Object? raw) =>
      values.firstWhere((o) => o.wire == raw, orElse: () => tell);
}

enum DuoRunResult {
  quiet,
  found,
  failed,

  /// A hora passou com tudo parado.
  skipped;

  static DuoRunResult fromWire(Object? raw) =>
      values.firstWhere((r) => r.name == raw, orElse: () => quiet);
}

/// O que você preenche numa rotina.
class DuoRoutineForm {
  const DuoRoutineForm({
    required this.request,
    required this.when,
    required this.looksAt,
    this.name = '',
    this.onFind = DuoOnFind.tell,
    this.alwaysTell = false,
  });

  /// Vazio: sai do pedido.
  final String name;

  /// O que ela faz, nas suas palavras.
  final String request;
  final DuoWhen when;
  final List<DuoSource> looksAt;
  final DuoOnFind onFind;

  /// Sem novidade, avisa mesmo assim.
  final bool alwaysTell;

  factory DuoRoutineForm.fromMap(Map<String, Object?> map) => DuoRoutineForm(
    name: map['name'] as String? ?? '',
    request: map['request'] as String? ?? '',
    when: DuoWhen.fromMap(map['when']),
    looksAt: [
      for (final source in DuoSource.values)
        if ((map['looks_at'] as List<Object?>? ?? const []).contains(
          source.wire,
        ))
          source,
    ],
    onFind: DuoOnFind.fromWire(map['on_find']),
    alwaysTell: map['always_tell'] as bool? ?? false,
  );

  Map<String, Object?> toMap() => {
    'name': name,
    'request': request,
    'when': when.toMap(),
    'looks_at': [for (final source in looksAt) source.wire],
    'on_find': onFind.wire,
    'always_tell': alwaysTell,
  };
}

/// O que ele olha sozinho, na hora marcada.
class DuoRoutine {
  const DuoRoutine({
    required this.id,
    required this.form,
    this.nextAt = 0,
    this.paused = false,
    this.running = false,
    this.last,
    this.history = const [],
  });

  final String id;
  final DuoRoutineForm form;

  /// A próxima vez, em ms.
  final int nextAt;

  /// Parada por você, ou por três falhas seguidas.
  final bool paused;
  final bool running;

  /// O que a última rodada disse.
  final String? last;

  /// As últimas rodadas, da mais antiga para a mais nova.
  final List<DuoRunResult> history;

  factory DuoRoutine.fromMap(Map<String, Object?> map) => DuoRoutine(
    id: map['id']! as String,
    form: DuoRoutineForm.fromMap(map),
    nextAt: map['next_at'] as int? ?? 0,
    paused: map['paused'] as bool? ?? false,
    running: map['running'] as bool? ?? false,
    last: map['last'] as String?,
    history: mapList(
      map['history'],
      (run) => DuoRunResult.fromWire(run['result']),
    ),
  );
}

/// O que o teste de uma rotina achou.
class DuoRoutineTried {
  const DuoRoutineTried({required this.found, required this.text});

  final bool found;
  final String text;

  factory DuoRoutineTried.fromMap(Map<String, Object?> map) => DuoRoutineTried(
    found: map['found'] as bool? ?? false,
    text: map['text'] as String? ?? '',
  );
}

enum DuoRoutineAction { pause, resume, run, remove }
