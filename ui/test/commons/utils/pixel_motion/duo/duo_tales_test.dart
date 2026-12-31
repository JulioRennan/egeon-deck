import 'package:egeon_deck/commons/utils/duo_faces.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_face.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_natures.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_rigs.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_scene.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_show.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_stage.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tale.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tales.dart';
import 'package:egeon_deck/theme/egeon_duo_art.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/duo_faces.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final faces = <String, DuoFace>{};
  final common = [for (final task in duoTasks) ...task.tales];

  setUpAll(() async {
    for (final id in duoFaces.keys) {
      faces[id] = await readDuoFace(id);
    }
  });

  DuoScene scene(String id) => DuoScene(DuoStage(), faces[id]!);

  Uint8List shot(DuoScene k, void Function() draw) {
    draw();
    return Uint8List.fromList(k.stage.rgba);
  }

  test('todo rosto tem marcação, cor e jeito', () {
    expect(duoRigs.keys, unorderedEquals(duoFaces.keys));
    expect(duoNatures.keys, unorderedEquals(duoFaces.keys));
    expect(EgeonDuoArt.faceColors.keys, unorderedEquals(duoFaces.keys));
  });

  test('os ids não se repetem', () {
    final tales = [
      ...common,
      for (final nature in duoNatures.values) ...nature.tales,
    ];
    expect({for (final tale in tales) tale.id}, hasLength(tales.length));
    expect({
      for (final nature in duoNatures.values) nature.quirk.id,
    }, hasLength(duoNatures.length));
    expect({for (final t in common) t.id}, containsAll(duoCalm.keys));
  });

  test('sem história, com o objeto na mão, é o próprio retrato', () {
    for (final id in faces.keys) {
      final k = scene(id);
      final still = shot(k, () {
        k
          ..frame = 0
          ..sink = 0
          ..stage.clear()
          ..me(held: 1);
      });
      expect(listEquals(still, duoPortrait(faces[id]!)), isTrue, reason: id);
    }
  });

  test('a história que é só do bicho começa e termina no retrato', () {
    for (final id in faces.keys) {
      final k = scene(id), still = duoPortrait(faces[id]!);
      for (final tale in duoNatures[id]!.tales) {
        for (final at in [0, tale.frames - 1]) {
          expect(
            listEquals(shot(k, () => tale.paint(k, at)), still),
            isTrue,
            reason: '$id, ${tale.id}, quadro $at',
          );
        }
      }
    }
  });

  test('toda história comum começa e termina no retrato', () {
    final still = duoPortrait(faces['dragao']!), k = scene('dragao');
    for (final tale in common) {
      // Com a mania no meio, a respiração chega ao fim mais adiantada.
      final late = duoCalm.containsKey(tale.id) ? DuoQuirk.frames : 0;
      for (final (at, beat) in [
        (0, 0),
        (tale.frames - 1, tale.frames - 1),
        (tale.frames - 1, tale.frames - 1 + late),
      ]) {
        expect(
          listEquals(shot(k, () => tale.paint(k, at, beat: beat)), still),
          isTrue,
          reason: '${tale.id}, quadro $at',
        );
      }
    }
  });

  test('toda história passa inteira, e nunca deixa o palco vazio', () {
    void play(DuoScene k, DuoTale tale, int step) {
      for (var at = 0; at < tale.frames; at += step) {
        tale.paint(k, at);
        final seen = Iterable<int>.generate(DuoStage.size * DuoStage.size)
            .any((p) => k.stage.rgba[p * 4 + 3] != 0);
        expect(seen, isTrue, reason: '${k.face.id}, ${tale.id}, quadro $at');
      }
    }

    for (final (n, id) in faces.keys.indexed) {
      final k = scene(id);
      for (final tale in duoNatures[id]!.tales) {
        play(k, tale, 2);
      }
      // As comuns, cada uma em alguns rostos: as 25 nos 24 demoram demais.
      for (final (m, tale) in common.indexed) {
        if ((n + m) % 6 == 0) play(k, tale, 7);
      }
    }
  });

  test('a mania não deixa resto: a história segue de onde parou', () {
    final acompanhando = duoTasks.firstWhere((t) => t.id == 'acompanhando');
    var seen = 0;
    for (final (n, id) in faces.keys.indexed) {
      final k = scene(id), alone = scene(id);
      final show = DuoShow(acompanhando, nature: duoNatures[id], seed: n);
      for (var was = false, i = 0; i < 6000; i++) {
        final at = show.frame;
        show.tick();
        if (was && show.quirk == null) {
          seen++;
          expect(show.frame, at, reason: id);
          final after = shot(k, () => show.paint(k));
          expect(k.mood, isNull, reason: id);
          final want = shot(
            alone,
            () => show.tale!.paint(alone, at, beat: at + DuoQuirk.frames),
          );
          expect(listEquals(after, want), isTrue, reason: id);
        }
        was = show.quirk != null;
        if (was) show.quirk!.paint(k, show.tale!, show.frame, i % 64);
      }
    }
    expect(seen, greaterThan(24));
  });
}
