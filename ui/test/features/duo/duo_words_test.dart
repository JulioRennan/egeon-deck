import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_states.dart';
import 'package:egeon_deck/commons/forms/clock_text.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';
import 'package:egeon_deck/features/duo/presentation/cubit/duo_presence_cubit.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_face.dart';
import 'package:egeon_deck/features/duo/presentation/widgets/duo_words.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/duo_fixtures.dart';

void main() {
  final board = DuoBoard(
    duos: const [],
    organization: duoOrganization([duoBench('b1', 'chat-rápido')]),
  );
  final now = DateTime(2026, 12, 31, 10);
  int at(int year, int month, int day) =>
      DateTime(year, month, day, 8).millisecondsSinceEpoch;

  test('o rosto mostra o que você faz com ele antes do que ele faz só', () {
    DuoScenery face(
      DuoDoing doing, {
      bool thinking = false,
      bool held = false,
      DuoPresenceState presence = const DuoPresenceNone(),
    }) => sceneryOf(
      duoWith(doing: doing, thinking: thinking, held: held),
      presence,
    );
    for (final scenery in DuoScenery.values) {
      expect(duoStateOf(scenery.id).name, isNotEmpty);
    }
    expect(face(DuoDoing.idle), DuoScenery.still);
    expect(face(DuoDoing.following), DuoScenery.working);
    expect(face(DuoDoing.delivered), DuoScenery.waiting);
    expect(face(DuoDoing.stuck), DuoScenery.trouble);
    expect(face(DuoDoing.following, held: true), DuoScenery.still);
    expect(face(DuoDoing.stuck, thinking: true), DuoScenery.thinking);
    const mine = DuoListening('egeon'), other = DuoListening('agro');
    expect(
      face(DuoDoing.stuck, thinking: true, presence: mine),
      DuoScenery.listening,
    );
    expect(face(DuoDoing.stuck, presence: other), DuoScenery.trouble);
    expect(
      face(DuoDoing.following, presence: const DuoSpeaking('egeon')),
      DuoScenery.speaking,
    );
  });

  test('sem lista não há conta: número antes dela é chute', () {
    final items = itemsIn([
      DuoItemState.verified,
      DuoItemState.claimed,
      DuoItemState.pending,
    ]);
    expect(jobCount(jobWith('a')), '');
    expect(
      jobCount(jobWith('a', state: DuoJobState.listing, items: items)),
      '',
    );
    expect(jobCount(jobWith('a', items: items)), '1 de 3');
  });

  test('a que traz o que entrou não diz que voltou da revisão', () {
    String now(DuoJobState state, {bool updating = false, String? link}) =>
        jobNow(
          DuoJob(
            id: 'a',
            title: 'a',
            request: '',
            project: 'p1',
            state: state,
            updating: updating,
            base: 'main',
            link: link,
          ),
        );
    expect(now(DuoJobState.fixing), 'Corrigindo o que voltou');
    expect(
      now(DuoJobState.fixing, updating: true),
      'Trazendo o que acabou de entrar',
    );
    expect(now(DuoJobState.checking, updating: true), 'Conferindo de novo');
    expect(now(DuoJobState.landing), 'Indo para a main');
    expect(
      now(DuoJobState.landing, link: 'https://x/pull/7'),
      'Falta aprovarem o pull request',
    );
    expect(now(DuoJobState.standby), 'Em espera');
  });

  test('o que ele faz agora, em palavras, é a cena do rosto', () {
    final job = jobWith('a', title: 'Chat rápido', workbench: 'b1');
    (String, String) say(
      DuoDoing doing, {
      bool held = false,
      List<DuoJob>? jobs,
      DuoPresenceState presence = const DuoPresenceNone(),
    }) => duoNow(
      duoWith(doing: doing, about: 'a', held: held, jobs: jobs ?? [job]),
      presence,
      now,
    );
    expect(say(DuoDoing.listing), ('Trabalhando', '1 bancada trabalhando'));
    expect(
      say(
        DuoDoing.waitingYou,
        jobs: [
          job,
          jobWith('b', state: DuoJobState.asking),
        ],
      ),
      ('Esperando você', '1 pedido para você, 1 bancada trabalhando'),
    );
    expect(say(DuoDoing.stuck), ('Deu problema', 'Chat rápido'));
    expect(say(DuoDoing.following, held: true).$1, 'Parado por você');
    expect(
      say(DuoDoing.following, presence: const DuoListening('egeon')).$1,
      'Ouvindo você',
    );
    expect(say(DuoDoing.idle, jobs: []), ('Parado', 'Nenhuma tarefa andando'));
    expect(
      duoNow(
        duoWith(
          routines: [
            routineWith('r', nextAt: at(2027, 1, 1)),
            routineWith('p', nextAt: at(2026, 12, 31), paused: true),
          ],
        ),
        const DuoPresenceNone(),
        now,
      ),
      ('Parado', 'Próxima rotina amanhã, 08:00'),
    );
  });

  test('a tarefa que espera diz pelo quê', () {
    String why(DuoWait waits, {int limit = 3, List<DuoJob> others = const []}) {
      final job = jobWith('x', state: DuoJobState.queued, waits: waits);
      return jobWhy(job, duoWith(limit: limit, jobs: [...others, job]), board);
    }

    expect(
      why(const DuoWaitFull()),
      'Já são 3 ao mesmo tempo. Começa quando uma terminar.',
    );
    expect(
      why(const DuoWaitFull(), limit: 1),
      'Ele faz uma por vez. Começa quando a outra terminar.',
    );
    expect(
      why(const DuoWaitAfter(['a']), others: [jobWith('a', title: 'Índice')]),
      'Depende de “Índice”. Começa quando ela entrar.',
    );
    expect(why(const DuoWaitHeld()), startsWith('Você mandou parar.'));
  });

  test('a parada diz por quê, no lugar de "Trabalhando"', () {
    for (final (pause, now, why) in [
      (DuoPause.stopped, 'Parada', 'Ninguém trabalha nela agora'),
      (DuoPause.deciding, 'Espera o Duo', 'e Egeon vai responder'),
      (DuoPause.asking, 'Espera uma resposta', 'Há uma pergunta aberta'),
      (DuoPause.failed, 'O serviço falhou', 'O modelo não respondeu'),
    ]) {
      final job = jobWith('x', pause: pause);
      expect(jobNow(job), now);
      expect(jobWhy(job, duoWith(jobs: [job]), board), contains(why));
    }
    expect(jobNow(jobWith('x')), 'Trabalhando');
  });

  test('a pronta diz o que foi conferido e o que você aceitou', () {
    String why(List<DuoItemState> items) => jobWhy(
      DuoJob(
        id: 'a',
        title: 'a',
        request: '',
        project: 'p1',
        state: DuoJobState.ready,
        items: itemsIn(items),
        done: items.length,
        total: items.length,
      ),
      duoWith(),
      board,
    );
    const ok = DuoItemState.verified, waived = DuoItemState.waived;
    expect(why([ok, ok]), '2 de 2 itens conferidos');
    expect(why([ok, waived, waived]), '1 conferido, 2 aceitos por você');
  });

  test('a concluída fora da principal não é desistida', () {
    final plan = jobWith('p', state: DuoJobState.done, apart: true);
    expect(jobNow(plan), 'Concluída');
    expect(resultPlace(plan), 'Fora da main');
    expect(pastParts(plan), ['Fora da main']);
    expect(plan.state.isOver && !plan.state.waitsYou, isTrue);
    final out = jobWith('d', state: DuoJobState.dropped);
    expect(pastCount([plan, out]), '1 feita, 1 desistida');
    final open = jobWith('a', apart: true);
    expect(jobWhy(open, duoWith(jobs: [open]), board), contains('não vai'));
    expect(resultPlace(jobWith('b')), 'Ainda não está na main');
  });

  test('os links do que ela entregou', () {
    expect(
      linksIn('Em [telas](https://x.y/a?b=1) e https://z.w/c. Só: http://k.'),
      ['https://x.y/a?b=1', 'https://z.w/c', 'http://k'],
    );
    expect(linksIn(null), isEmpty);
  });

  test('os dias do histórico', () {
    expect(dayTitle(at(2026, 12, 31), now), 'Hoje');
    expect(dayTitle(at(2026, 12, 30), now), 'Ontem');
    expect(dayTitle(at(2026, 12, 29), now), 'Terça, 29 de dezembro');
  });

  test('o resumo põe na frente o que espera você', () {
    final duo = duoWith(
      jobs: [
        jobWith('a'),
        jobWith('b', state: DuoJobState.ready),
        jobWith('c', state: DuoJobState.queued),
        jobWith('d', state: DuoJobState.merged),
      ],
    );
    expect(duoSummary(duo), '1 esperando você, 1 em andamento, 1 na fila');
    expect(duoSummary(duoWith()), 'Sem tarefa');
  });

  test('as horas de uma rotina', () {
    expect(momentText(at(2026, 12, 31), now), 'hoje, 08:00');
    expect(momentText(at(2027, 1, 1), now), 'amanhã, 08:00');
    expect(momentText(at(2027, 1, 4), now), 'segunda, 08:00');
    expect(momentText(at(2027, 1, 12), now), '12 de janeiro, 08:00');
    expect(whenText(const DuoEvery(30)), 'A cada 30 minutos');
    expect(whenText(const DuoEvery(60)), 'A cada 1 hora');
    expect(
      whenText(const DuoAt(DuoDays.mondays, '09:30')),
      'Toda segunda, 09:30',
    );
  });

  test('a frase da rotina diz tudo o que ela vai fazer', () {
    expect(
      routineSentence(
        const DuoRoutineForm(
          request: 'x',
          when: DuoAt(DuoDays.daily, '08:00'),
          looksAt: [DuoSource.workbenches, DuoSource.issuesAndPrs],
          onFind: DuoOnFind.suggest,
        ),
        'Egeon',
      ),
      'Todo dia, 08:00, Egeon olha as bancadas, as issues e os PRs. Se achar '
      'algo, sugere uma tarefa e espera o seu sim. Sem novidade, fica quieto.',
    );
  });

  test('a hora aceita o jeito de quem digita', () {
    expect(clockOf('8'), '08:00');
    expect(clockOf('8:5'), '08:05');
    expect(clockOf('08h30'), '08:30');
    expect(clockOf('1730'), '17:30');
    for (final wrong in ['', '24:00', '8:60', 'oito', '12345']) {
      expect(clockOf(wrong), isNull, reason: wrong);
    }
  });
}
