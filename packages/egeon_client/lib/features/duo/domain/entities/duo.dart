import '../../../../commons/utils/wire.dart';
import 'duo_errand.dart';
import 'duo_job.dart';
import 'duo_line.dart';
import 'duo_profile.dart';
import 'duo_routine.dart';

/// O que o Duo está fazendo agora. Quem decide é o core.
enum DuoDoing {
  idle('idle'),
  listing('listing'),
  calling('calling'),
  following('following'),
  checking('checking'),
  sendingBack('sending_back'),
  waitingYou('waiting_you'),

  /// Pronta, falta o seu sim.
  delivered('delivered'),
  stuck('stuck');

  const DuoDoing(this.wire);

  final String wire;

  static DuoDoing fromWire(Object? raw) =>
      values.firstWhere((d) => d.wire == raw, orElse: () => idle);
}

enum DuoShowState {
  /// O site está subindo.
  rising,
  open,
  failed;

  static DuoShowState fromWire(Object? raw) =>
      values.firstWhere((s) => s.name == raw, orElse: () => rising);
}

/// O resultado aberto ao lado da conversa.
class DuoShowing {
  const DuoShowing({required this.job, required this.state, this.why});

  final String job;
  final DuoShowState state;

  /// Por que não abriu.
  final String? why;

  factory DuoShowing.fromMap(Map<String, Object?> map) => DuoShowing(
    job: map['task'] as String? ?? '',
    state: DuoShowState.fromWire(map['state']),
    why: map['why'] as String?,
  );
}

/// Um Duo, como o core o manda no tópico `duos`.
class Duo {
  const Duo({
    required this.profile,
    this.doing = DuoDoing.idle,
    this.about,
    this.held = false,
    this.thinking = false,
    this.waiting = 0,
    this.queued = 0,
    this.jobs = const [],
    this.lines = const [],
    this.memory = const [],
    this.routines = const [],
    this.errands = const [],
    this.showing,
  });

  final DuoProfile profile;
  final DuoDoing doing;

  /// O id da tarefa de que [doing] fala.
  final String? about;

  /// Você mandou parar tudo: nada novo começa até você mandar.
  final bool held;

  /// Escreve uma resposta para você neste momento.
  final bool thinking;

  /// Tarefas que esperam você.
  final int waiting;

  /// Tarefas que esperam a vez.
  final int queued;

  /// Da mais antiga para a mais nova.
  final List<DuoJob> jobs;
  final List<DuoLine> lines;
  final List<DuoFact> memory;
  final List<DuoRoutine> routines;

  /// Os recados que a conversa cita.
  final List<DuoErrand> errands;

  /// Nulo quando nada está aberto.
  final DuoShowing? showing;

  String get id => profile.id;
  String get name => profile.name;

  DuoJob? job(String? id) {
    for (final job in jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  DuoRoutine? routine(String? id) {
    for (final routine in routines) {
      if (routine.id == id) return routine;
    }
    return null;
  }

  DuoErrand? errand(int? id) {
    for (final errand in errands) {
      if (errand.id == id) return errand;
    }
    return null;
  }

  factory Duo.fromMap(Map<String, Object?> map) => Duo(
    profile: DuoProfile.fromMap(map),
    doing: DuoDoing.fromWire(map['mood']),
    about: map['about'] as String?,
    held: map['held'] as bool? ?? false,
    thinking: map['thinking'] as bool? ?? false,
    waiting: map['waiting'] as int? ?? 0,
    queued: map['queued'] as int? ?? 0,
    jobs: mapList(map['tasks'], DuoJob.fromMap),
    lines: mapList(map['lines'], DuoLine.fromMap),
    memory: mapList(map['memory'], DuoFact.fromMap),
    routines: mapList(map['routines'], DuoRoutine.fromMap),
    errands: mapList(map['errands'], DuoErrand.fromMap),
    showing: switch (map['showing']) {
      final Map<String, Object?> showing => DuoShowing.fromMap(showing),
      _ => null,
    },
  );
}
