import 'entities/duo.dart';
import 'entities/duo_board.dart';
import 'entities/duo_errand.dart';
import 'entities/duo_job.dart';
import 'entities/duo_line.dart';
import 'entities/duo_routine.dart';
import 'errors/duo_error.dart';
import 'duo_scenery.dart';

/// Os textos do Duo num lugar só: toda tela, no computador e no celular, diz o
/// mesmo do mesmo estado.

String duoErrorText(DuoError error) => switch (error) {
  DuoRefused(:final message) => message,
  DuoOffline() => 'O app perdeu a conexão com o core.',
};

String _many(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// A linha embaixo do nome dele, no alto da tela.
String duoSummary(Duo duo) {
  final running = duo.jobs.where((j) => j.state.isRunning).length;
  final yours = duo.jobs.where((j) => j.state == DuoJobState.withYou).length;
  final parts = [
    if (duo.held) 'Parado por você',
    if (duo.waiting > 0) '${duo.waiting} esperando você',
    if (running > 0) '$running em andamento',
    if (yours > 0) '$yours com você',
    if (duo.queued > 0) '${duo.queued} na fila',
  ];
  return parts.isEmpty ? 'Sem tarefa' : parts.join(', ');
}

/// O mesmo onde não cabe tudo: esperando você, é só isso que importa.
String duoBrief(Duo duo) =>
    duo.waiting > 0 ? '${duo.waiting} esperando você' : duoSummary(duo);

/// O que a tarefa vive agora, em uma linha.
String jobNow(DuoJob job) => switch (job.state) {
  _ when job.pause != null => switch (job.pause!) {
    DuoPause.stopped => 'Parada',
    DuoPause.deciding => 'Espera o Duo',
    DuoPause.asking => 'Espera uma resposta',
    DuoPause.failed => 'O serviço falhou',
  },
  DuoJobState.standby => 'Em espera',
  DuoJobState.queued => 'Na fila',
  DuoJobState.opening => 'Abrindo a bancada',
  DuoJobState.listing => 'Montando a lista',
  DuoJobState.fixing when job.updating => 'Trazendo o que acabou de entrar',
  DuoJobState.checking when job.updating => 'Conferindo de novo',
  DuoJobState.working => 'Trabalhando',
  DuoJobState.checking => 'Conferindo a entrega',
  DuoJobState.fixing => 'Corrigindo o que voltou',
  DuoJobState.asking => 'Espera a sua resposta',
  DuoJobState.withYou => 'Com você',
  DuoJobState.blocked => 'Travou',
  DuoJobState.ready => 'Pronta, falta o seu sim',
  DuoJobState.landing when job.link != null => 'Falta aprovarem o pull request',
  DuoJobState.landing => 'Indo para a ${mainName(job)}',
  DuoJobState.merged when job.inPlace => 'Concluída',
  DuoJobState.merged => 'Na ${mainName(job)}',
  DuoJobState.done => 'Concluída',
  DuoJobState.dropped => 'Desistida',
};

/// Onde está o que ela fez, para quem o vê aberto.
String resultPlace(DuoJob job) => switch (job) {
  DuoJob(state: DuoJobState.merged) || DuoJob(inPlace: true) => jobNow(job),
  DuoJob(state: DuoJobState.done) ||
  DuoJob(apart: true) => 'Fora da ${mainName(job)}',
  _ => 'Ainda não está na ${mainName(job)}',
};

/// O histórico numa linha: "4 de 4", "Fora da main", "desistida".
List<String> pastParts(DuoJob job) => [
  if (jobCount(job) case final count when count.isNotEmpty) count,
  if (job.state == DuoJobState.done && !job.inPlace) 'Fora da ${mainName(job)}',
  if (job.state == DuoJobState.dropped) 'desistida',
];

/// "2 feitas, 1 desistida".
String pastCount(List<DuoJob> jobs) {
  final done = jobs.where((j) => j.state.isDone).length;
  return [
    if (done > 0) _many(done, 'feita', 'feitas'),
    if (done < jobs.length)
      _many(jobs.length - done, 'desistida', 'desistidas'),
  ].join(', ');
}

/// Os endereços citados num texto. Um design feito fora do projeto só abre por
/// aqui.
List<String> linksIn(String? text) => {
  for (final found in RegExp(r'https?://[^\s<>"\])]+').allMatches(text ?? ''))
    found[0]!.replaceFirst(RegExp(r'[.,;:!?*]+$'), ''),
}.toList();

/// "Para tudo", como o core o entende (D26): só a frase inteira conta. A tela
/// pergunta para não mandar a ordem como resposta a uma pergunta dele.
bool isDuoStop(String text) =>
    const {
      'para tudo',
      'pare tudo',
      'pára tudo',
      'parar tudo',
      'stop',
    }.contains(
      text
          .trim()
          .replaceFirst(RegExp(r'[.!]+$'), '')
          .toLowerCase()
          .replaceAll(RegExp(r'\s+'), ' '),
    );

/// A branch para onde a tarefa vai.
String mainName(DuoJob job) => job.base ?? 'principal';

/// A linha embaixo de [jobNow]: por que espera, o que está fazendo ou, sem nada
/// a dizer, o projeto.
String jobWhy(DuoJob job, Duo duo, DuoBoard board) {
  final project = board.projectName(job.project);
  return switch (job.state) {
    _ when job.pause != null => switch (job.pause!) {
      DuoPause.stopped => 'Ninguém trabalha nela agora',
      DuoPause.deciding => 'A bancada parou, e ${duo.name} vai responder',
      DuoPause.asking => 'Há uma pergunta aberta na bancada',
      DuoPause.failed => 'O modelo não respondeu na bancada',
    },
    DuoJobState.standby when job.request.isEmpty =>
      'Começa no seu primeiro pedido',
    DuoJobState.standby => 'Começa no seu próximo pedido',
    DuoJobState.queued => _waits(job, duo) ?? project,
    DuoJobState.withYou => '${duo.name} não mexe nela até você devolver',
    DuoJobState.ready when job.total > 0 => _checked(job),
    DuoJobState.landing when job.link != null =>
      'Ela fecha sozinha quando entrar',
    DuoJobState.done => 'O que ela fez está guardado',
    _ when job.apart && !job.state.isOver =>
      '$project · não vai para a ${mainName(job)}',
    _ => project,
  };
}

String? _waits(DuoJob job, Duo duo) => switch (job.waits) {
  null => null,
  DuoWaitHeld() => 'Você mandou parar. Diga "pode seguir" para ela começar.',
  DuoWaitAfter(:final jobs) => () {
    final names = [for (final id in jobs) '“${duo.job(id)?.title ?? id}”'];
    return names.length < 2
        ? 'Depende de ${names.join()}. Começa quando ela entrar.'
        : 'Depende de ${names.join(' e ')}. Começa quando elas entrarem.';
  }(),
  DuoWaitFull() when duo.profile.limit == 1 =>
    'Ele faz uma por vez. Começa quando a outra terminar.',
  DuoWaitFull() =>
    'Já são ${duo.profile.limit} ao mesmo tempo. Começa quando uma terminar.',
};

/// "4 de 4 itens conferidos", "2 conferidos, 2 aceitos por você".
String _checked(DuoJob job) {
  final waived = job.items.where((i) => i.state == DuoItemState.waived).length;
  return waived == 0
      ? '${job.done} de ${_many(job.total, 'item conferido', 'itens conferidos')}'
      : '${_many(job.done - waived, 'conferido', 'conferidos')}, '
            '${_many(waived, 'aceito por você', 'aceitos por você')}';
}

/// O que valia quando ele mostrou este cartão da tarefa.
String cardThen(DuoCardKind kind) => switch (kind) {
  DuoCardKind.bench => 'Bancada aberta',
  DuoCardKind.delivery => 'Entregue e conferida',
  DuoCardKind.question => 'Perguntou a você',
  DuoCardKind.stuck => 'Travou',
  DuoCardKind.kept => 'A bancada ficou',
  DuoCardKind.task ||
  DuoCardKind.status ||
  DuoCardKind.routine ||
  DuoCardKind.errand ||
  DuoCardKind.benches ||
  DuoCardKind.remove ||
  DuoCardKind.memory => 'Tarefa',
};

/// Em que pé está um recado.
String errandNow(DuoErrand errand) => switch (errand.state) {
  DuoErrandState.waiting => 'Espera ele terminar o que faz',
  DuoErrandState.working => 'Trabalhando nisso',
  DuoErrandState.back => 'Respondeu',
  DuoErrandState.lost => 'Sem resposta',
};

/// O que se passa numa bancada, em poucas palavras: a tarefa que está nela ou
/// quem trabalha agora.
String benchNow(DuoBoard board, String workbench) {
  if (board.ofBench(workbench) case (_, final job)) return jobNow(job);
  final drawing = board.drawing(workbench);
  if (drawing == null) return 'Parada';
  if (drawing.asking.isNotEmpty) {
    return drawing.asking.length == 1
        ? '${drawing.asking.first} espera você'
        : '${drawing.asking.length} agentes esperam você';
  }
  return switch (drawing.working.length) {
    0 => 'Parada',
    1 => '${drawing.working.first} trabalhando',
    final n => '$n agentes trabalhando',
  };
}

/// O que a bancada diz à direita, no menu; nulo, ela só trabalha.
String? benchNote(DuoJobState state) => switch (state) {
  DuoJobState.asking || DuoJobState.blocked => 'espera você',
  DuoJobState.ready => 'pronta',
  DuoJobState.withYou => 'com você',
  DuoJobState.queued => 'na fila',
  DuoJobState.standby => 'em espera',
  _ => null,
};

/// "4 de 8"; vazio enquanto não há lista: número antes dela é chute.
String jobCount(DuoJob job) =>
    job.total == 0 || job.state == DuoJobState.listing
    ? ''
    : '${job.done} de ${job.total}';

/// "6 arquivos mudaram, commit 9f8e7d6".
String deliveryText(DuoDelivery delivery) => [
  if (delivery.files > 0)
    _many(delivery.files, 'arquivo mudou', 'arquivos mudaram'),
  if (delivery.commit.isNotEmpty)
    'commit ${delivery.commit.length > 7 ? delivery.commit.substring(0, 7) : delivery.commit}',
].join(', ');

/// O que ele faz agora, no fim da conversa: o título e a linha de baixo. É a
/// mesma cena do rosto, em palavras.
(String, String) sceneryText(Duo duo, DuoScenery scenery, DateTime now) {
  final title = duo.job(duo.about)?.title ?? '';
  return switch (scenery) {
    DuoScenery.listening => ('Ouvindo você', 'Pode continuar'),
    DuoScenery.thinking => ('Pensando', 'Lendo o que você disse'),
    DuoScenery.speaking => ('Falando', 'Respondendo você'),
    DuoScenery.still when duo.held => (
      'Parado por você',
      'Diga "pode seguir" para ele voltar',
    ),
    DuoScenery.still => (
      'Parado',
      switch (nextRoutine(duo, now)) {
        null => 'Nenhuma tarefa andando',
        final at => 'Próxima rotina $at',
      },
    ),
    DuoScenery.working => ('Trabalhando', _running(duo) ?? title),
    DuoScenery.waiting => (
      'Esperando você',
      [
        if (duo.waiting > 0)
          _many(duo.waiting, 'pedido para você', 'pedidos para você')
        else if (title.isNotEmpty)
          title,
        ?_running(duo),
      ].join(', '),
    ),
    DuoScenery.trouble => ('Deu problema', title),
  };
}

/// "2 bancadas trabalhando"; nulo, nenhuma.
String? _running(Duo duo) {
  final n = duo.jobs.where((j) => j.state.isRunning).length;
  return n == 0
      ? null
      : _many(n, 'bancada trabalhando', 'bancadas trabalhando');
}

/// "amanhã, 08:00"; nulo, sem rotina ligada.
String? nextRoutine(Duo duo, DateTime now) {
  final waiting = [
    for (final r in duo.routines)
      if (!r.paused) r,
  ]..sort((a, b) => a.nextAt.compareTo(b.nextAt));
  final next = waiting.firstOrNull;
  return next == null ? null : momentText(next.nextAt, now);
}

// ── Horas ────────────────────────────────────────────────────────────────

const _weekdays = [
  'segunda',
  'terça',
  'quarta',
  'quinta',
  'sexta',
  'sábado',
  'domingo',
];
const _months = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];

String _clock(DateTime at) =>
    '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';

/// "12 de dezembro".
String dayText(int ms) {
  final at = DateTime.fromMillisecondsSinceEpoch(ms);
  return '${at.day} de ${_months[at.month - 1]}';
}

/// "Hoje", "Ontem", "Terça, 29 de dezembro".
String dayTitle(int ms, DateTime now) {
  final at = DateTime.fromMillisecondsSinceEpoch(ms);
  return switch (_days(at, now)) {
    0 => 'Hoje',
    -1 => 'Ontem',
    _ => '${_capital(_weekdays[at.weekday - 1])}, ${dayText(ms)}',
  };
}

String _capital(String word) => word[0].toUpperCase() + word.substring(1);

/// "14:05".
String clockText(int ms) => _clock(DateTime.fromMillisecondsSinceEpoch(ms));

int _days(DateTime at, DateTime now) => DateTime.utc(
  at.year,
  at.month,
  at.day,
).difference(DateTime.utc(now.year, now.month, now.day)).inDays;

/// "hoje, 08:00", "amanhã, 08:00", "segunda, 08:00", "12 de janeiro, 08:00".
String momentText(int ms, DateTime now) {
  final at = DateTime.fromMillisecondsSinceEpoch(ms);
  final days = _days(at, now);
  final day = switch (days) {
    0 => 'hoje',
    1 => 'amanhã',
    > 1 && < 7 => _weekdays[at.weekday - 1],
    _ => dayText(ms),
  };
  return '$day, ${_clock(at)}';
}

/// "2 horas", "30 minutos".
String intervalText(int minutes) => minutes % 60 == 0
    ? _many(minutes ~/ 60, 'hora', 'horas')
    : _many(minutes, 'minuto', 'minutos');

/// "Dias úteis, 08:00", "A cada 2 horas".
String whenText(DuoWhen when) => switch (when) {
  DuoAt(:final days, :final time) => '${daysText(days)}, $time',
  DuoEvery(:final minutes) => 'A cada ${intervalText(minutes)}',
};

String daysText(DuoDays days) => switch (days) {
  DuoDays.daily => 'Todo dia',
  DuoDays.weekdays => 'Dias úteis',
  DuoDays.mondays => 'Toda segunda',
};

String sourceText(DuoSource source) => switch (source) {
  DuoSource.workbenches => 'Bancadas',
  DuoSource.issuesAndPrs => 'Issues e PRs',
};

/// "Próxima amanhã, 08:00", "Parada", "Rodando agora".
String routineNext(DuoRoutine routine, DateTime now) => routine.running
    ? 'Rodando agora'
    : routine.paused
    ? 'Parada'
    : 'Próxima ${momentText(routine.nextAt, now)}';

/// O nome da rotina; sem um, o começo do pedido.
String routineName(DuoRoutineForm form) {
  if (form.name.isNotEmpty) return form.name;
  final words = form.request.trim().split(RegExp(r'\s+'));
  return words.length <= 6 ? words.join(' ') : '${words.take(6).join(' ')}…';
}

/// A rotina numa frase, para você conferir antes de guardar.
String routineSentence(DuoRoutineForm form, String duo) {
  final looks = switch ((
    form.looksAt.contains(DuoSource.workbenches),
    form.looksAt.contains(DuoSource.issuesAndPrs),
  )) {
    (true, true) => 'as bancadas, as issues e os PRs',
    (true, false) => 'as bancadas',
    (false, true) => 'as issues e os PRs',
    (false, false) => 'o que você marcar',
  };
  final found = switch (form.onFind) {
    DuoOnFind.tell => 'avisa você na conversa',
    DuoOnFind.suggest => 'sugere uma tarefa e espera o seu sim',
    DuoOnFind.openTask => 'abre a tarefa, que entra na fila',
  };
  final quiet = form.alwaysTell ? 'avisa mesmo assim' : 'fica quieto';
  return '${whenText(form.when)}, $duo olha $looks. '
      'Se achar algo, $found. Sem novidade, $quiet.';
}
