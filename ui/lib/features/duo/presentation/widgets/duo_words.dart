import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_job.dart';
import '../../domain/entities/duo_line.dart';
import '../../domain/entities/duo_routine.dart';
import '../../domain/errors/duo_error.dart';

/// Os textos do Duo num lugar só: o menu, a conversa e a faixa da bancada
/// dizem o mesmo do mesmo estado.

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

/// O que a tarefa vive agora, em uma linha.
String jobNow(DuoJob job) {
  final doing = job.items
      .where((i) => i.state == DuoItemState.doing)
      .firstOrNull
      ?.text;
  return switch (job.state) {
    DuoJobState.queued => 'Na fila',
    DuoJobState.opening => 'Abrindo a bancada',
    DuoJobState.listing => 'Montando a lista',
    DuoJobState.working => doing ?? 'Trabalhando',
    DuoJobState.checking => 'Conferindo a entrega',
    DuoJobState.fixing => doing ?? 'Corrigindo o que voltou',
    DuoJobState.asking => 'Espera a sua resposta',
    DuoJobState.withYou => 'Com você',
    DuoJobState.blocked => 'Travou',
    DuoJobState.ready => 'Pronta, falta o seu sim',
    DuoJobState.merged => 'Merge feito',
    DuoJobState.dropped => 'Encerrada sem merge',
  };
}

/// O que valia quando ele mostrou este cartão da tarefa.
String cardThen(DuoCardKind kind) => switch (kind) {
  DuoCardKind.bench => 'Bancada aberta',
  DuoCardKind.delivery => 'Entregue e conferida',
  DuoCardKind.question => 'Perguntou a você',
  DuoCardKind.stuck => 'Travou',
  DuoCardKind.task || DuoCardKind.status || DuoCardKind.routine => 'Tarefa',
};

/// O que a bancada diz à direita, no menu; nulo, ela só trabalha.
String? benchNote(DuoJobState state) => switch (state) {
  DuoJobState.asking || DuoJobState.blocked => 'espera você',
  DuoJobState.ready => 'pronta',
  DuoJobState.withYou => 'com você',
  DuoJobState.queued => 'na fila',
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

/// O que ele faz agora, no fim da conversa: o título e a linha de baixo.
(String, String) duoNow(Duo duo, DuoBoard board, DateTime now) {
  if (duo.held) {
    return ('Parado por você', 'Diga "pode seguir" para ele voltar');
  }
  final job = duo.job(duo.about);
  final title = job?.title ?? '';
  final items = job == null || jobCount(job).isEmpty
      ? title
      : '${job.done} de ${_many(job.total, 'item pronto', 'itens prontos')}';
  return switch (duo.doing) {
    DuoDoing.listing => ('Montando a lista', title),
    DuoDoing.calling => ('Chamando a bancada', title),
    DuoDoing.following => (
      'Acompanhando ${job == null ? 'a bancada' : board.benchOf(job)?.name ?? 'a bancada'}',
      items,
    ),
    DuoDoing.checking => ('Conferindo a entrega', items),
    DuoDoing.sendingBack => ('Devolvendo para corrigir', title),
    DuoDoing.waitingYou => ('Esperando você', title),
    DuoDoing.delivered => ('Entregou', title),
    DuoDoing.stuck => ('Travou', title),
    DuoDoing.idle => ('Sem tarefa', _nextRoutine(duo, now)),
  };
}

String _nextRoutine(Duo duo, DateTime now) {
  final waiting = [
    for (final r in duo.routines)
      if (!r.paused) r,
  ]..sort((a, b) => a.nextAt.compareTo(b.nextAt));
  final next = waiting.firstOrNull;
  return next == null
      ? 'Peça o que quiser'
      : 'Próxima rotina ${momentText(next.nextAt, now)}';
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

/// "hoje, 08:00", "amanhã, 08:00", "segunda, 08:00", "12 de janeiro, 08:00".
String momentText(int ms, DateTime now) {
  final at = DateTime.fromMillisecondsSinceEpoch(ms);
  final days = DateTime.utc(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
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
