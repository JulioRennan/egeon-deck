import 'entities/duo.dart';
import 'entities/duo_job.dart';
import 'entities/duo_line.dart';

/// O que espera você vem primeiro.
int duoWeight(DuoJobState state) => switch (state) {
  DuoJobState.asking || DuoJobState.blocked => 0,
  DuoJobState.ready => 1,
  _ => 2,
};

/// As tarefas que têm (ou estão abrindo) bancada, na ordem do menu.
List<DuoJob> duoMenuJobs(Duo duo) {
  final jobs = [
    for (final job in duo.jobs)
      if (!job.state.isOver &&
          (job.workbench != null || job.state != DuoJobState.queued))
        job,
  ];
  // `sort` não promete manter a ordem dos iguais: o índice desempata.
  final order = [for (final (i, job) in jobs.indexed) (job, i)]
    ..sort((a, b) {
      final byWeight = duoWeight(a.$1.state).compareTo(duoWeight(b.$1.state));
      return byWeight != 0 ? byWeight : a.$2.compareTo(b.$2);
    });
  return [for (final (job, _) in order) job];
}

/// As que ainda pedem algo de alguém: as do menu, a fila e a que entrou e
/// deixou a bancada para trás.
List<DuoJob> duoOpenJobs(Duo duo) {
  final running = duoMenuJobs(duo);
  final shown = {for (final job in running) job.id};
  return [
    ...running,
    for (final job in duo.jobs)
      if (!shown.contains(job.id) && (!job.state.isOver || job.kept != null))
        job,
  ];
}

/// As terminadas, da última para a primeira.
List<DuoJob> duoPastJobs(Duo duo) => [
  for (final job in duo.jobs)
    if (job.state.isOver && job.kept == null) job,
]..sort((a, b) => closedAtOf(b).compareTo(closedAtOf(a)));

/// A de antes de haver a hora do fim conta no dia em que foi pedida.
int closedAtOf(DuoJob job) => job.closedAt ?? job.createdAt;

/// Do que é o cartão desta fala: a tarefa, ou o quadro de todas. Nulo, sem
/// cartão ou de algo que não se repete na conversa.
String? duoSubject(DuoLine line) => switch (line.card?.kind) {
  null ||
  DuoCardKind.routine ||
  DuoCardKind.errand ||
  DuoCardKind.benches ||
  DuoCardKind.remove ||
  DuoCardKind.memory => null,
  DuoCardKind.status => '',
  DuoCardKind.task ||
  DuoCardKind.bench ||
  DuoCardKind.delivery ||
  DuoCardKind.question ||
  DuoCardKind.stuck ||
  DuoCardKind.kept => line.card?.job,
};

/// Quem espera você vem primeiro; o resto fica na ordem do computador.
List<Duo> duosInOrder(List<Duo> duos) => [
  for (final duo in duos)
    if (duo.waiting > 0) duo,
  for (final duo in duos)
    if (duo.waiting == 0) duo,
];
