import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_natures.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_show.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tale.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tales.dart';
import 'package:flutter_test/flutter_test.dart';

DuoTask task(String id) => duoTasks.firstWhere((t) => t.id == id);

/// As próximas [count] histórias, na ordem, com o que houve em cada uma.
List<(DuoTale, bool)> watch(DuoShow show, int count) {
  final seen = <(DuoTale, bool)>[];
  DuoTale? now;
  var quirk = false;
  while (seen.length < count) {
    show.tick();
    if (show.quirk != null) quirk = true;
    if (show.tale == now) continue;
    if (now != null) seen.add((now, quirk));
    now = show.tale;
    quirk = false;
  }
  return seen;
}

void main() {
  test(
    'passam todas antes de repetir, e nunca a mesma duas vezes seguidas',
    () {
      for (final task in duoTasks) {
        for (var seed = 0; seed < 5; seed++) {
          final show = DuoShow(task, seed: seed), all = task.tales.length;
          final seen = [for (final (tale, _) in watch(show, all * 4)) tale];
          for (var round = 0; round < 4; round++) {
            expect(
              seen.sublist(round * all, (round + 1) * all).toSet(),
              task.tales.toSet(),
              reason: '${task.id}, volta $round',
            );
          }
          if (all < 2) continue;
          for (var i = 1; i < seen.length; i++) {
            expect(seen[i], isNot(seen[i - 1]), reason: task.id);
          }
        }
      }
    },
  );

  test('nos estados longos, abre com a história que é só do bicho', () {
    for (final nature in duoNatures.values) {
      for (final task in duoTasks) {
        final show = DuoShow(task, nature: nature, seed: 3);
        final (first, _) = watch(show, 1).single;
        expect(nature.tales.contains(first), task.long, reason: task.id);
      }
    }
  });

  test('a mania escapa nas histórias comuns, nunca na que é só dele', () {
    final nature = duoNatures['dragao']!;
    final show = DuoShow(task('acompanhando'), nature: nature, seed: 1);
    final seen = watch(show, 60);
    final own = seen.where((s) => nature.tales.contains(s.$1));
    final quirks = seen.where((s) => s.$2);
    expect(own, isNotEmpty);
    expect(own.any((s) => s.$2), isFalse);
    expect(quirks.length, inInclusiveRange(10, 50));
  });

  test('a tarefa nova entra na hora, e o bicho novo não herda a história', () {
    final show = DuoShow(task('folga'), nature: duoNatures['dragao'], seed: 2);
    while (show.tale == null) {
      show.tick();
    }
    expect(duoNatures['dragao']!.tales, contains(show.tale));
    show.nature = duoNatures['yeti'];
    expect(duoNatures['dragao']!.tales, isNot(contains(show.tale)));
    show.task = task('esperando');
    expect(task('esperando').tales, contains(show.tale));
    expect(show.frame, 0);
  });
}
