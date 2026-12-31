import 'package:egeon_deck/commons/forms/clock_text.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tales.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_deck/features/duo/domain/entities/duo_routine.dart';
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

  test('cada estado conta uma história que existe', () {
    final known = {for (final task in duoTasks) task.id};
    for (final doing in DuoDoing.values) {
      expect(known, contains(duoTaskOf(doing).id));
    }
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

  test('o que ele faz agora, com a tarefa ou o progresso', () {
    final job = jobWith(
      'a',
      title: 'Chat rápido',
      workbench: 'b1',
      items: itemsIn([DuoItemState.verified, DuoItemState.doing]),
    );
    (String, String) say(DuoDoing doing, {bool held = false}) => duoNow(
      duoWith(doing: doing, about: 'a', held: held, jobs: [job]),
      board,
      now,
    );
    expect(say(DuoDoing.listing), ('Montando a lista', 'Chat rápido'));
    expect(say(DuoDoing.following), (
      'Acompanhando chat-rápido',
      '1 de 2 itens prontos',
    ));
    expect(say(DuoDoing.waitingYou), ('Esperando você', 'Chat rápido'));
    expect(say(DuoDoing.following, held: true).$1, 'Parado por você');
    expect(duoNow(duoWith(), board, now), ('Sem tarefa', 'Peça o que quiser'));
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
