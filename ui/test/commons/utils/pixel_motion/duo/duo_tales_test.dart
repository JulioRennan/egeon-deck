import 'package:egeon_deck/commons/utils/duo_faces.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_face.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_natures.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_rigs.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_scene.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_stage.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_state_show.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_states.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/duo/duo_tale.dart';
import 'package:egeon_deck/theme/egeon_duo_art.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/duo_faces.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final faces = <String, DuoFace>{};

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
    final tales = [for (final nature in duoNatures.values) ...nature.tales];
    expect({for (final tale in tales) tale.id}, hasLength(tales.length));
    expect({
      for (final nature in duoNatures.values) nature.quirk.id,
    }, hasLength(duoNatures.length));
    expect({for (final s in duoStates) s.id}, hasLength(duoStates.length));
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

  test('toda história passa inteira, e nunca deixa o palco vazio', () {
    void play(DuoScene k, DuoTale tale, int step) {
      for (var at = 0; at < tale.frames; at += step) {
        tale.paint(k, at);
        final seen = Iterable<int>.generate(DuoStage.size * DuoStage.size)
            .any((p) => k.stage.rgba[p * 4 + 3] != 0);
        expect(seen, isTrue, reason: '${k.face.id}, ${tale.id}, quadro $at');
      }
    }

    for (final id in faces.keys) {
      final k = scene(id);
      for (final tale in duoNatures[id]!.tales) {
        play(k, tale, 2);
      }
    }
  });

  DuoState state(String id) => duoStates.firstWhere((s) => s.id == id);

  bool same(DuoScene k, void Function() a, void Function() b) =>
      listEquals(shot(k, a), shot(k, b));

  test('toda cena se desenha em todo rosto, do começo ao fim da volta', () {
    for (final (n, id) in faces.keys.indexed) {
      final k = scene(id);
      for (final state in duoStates) {
        expect(state.pose, lessThan(state.turn), reason: state.id);
        for (var at = n % 5; at < state.entry + state.turn; at += 5) {
          state.paint(k, at);
          final seen = Iterable<int>.generate(DuoStage.size * DuoStage.size)
              .any((p) => k.stage.rgba[p * 4 + 3] != 0);
          expect(seen, isTrue, reason: '$id, ${state.id}, quadro $at');
        }
      }
    }
  });

  test('o mesmo estado de novo não recomeça a cena; outro entra na hora', () {
    final show = DuoStateShow(state('trabalhando'));
    for (var i = 0; i < 40; i++) {
      show.tick();
    }
    show.state = state('trabalhando');
    expect(show.frame, 40);
    show.state = state('esperando');
    expect((show.frame, show.state.id), (0, 'esperando'));
  });

  test('a mania só passa onde cabe, e devolve a cena onde parou', () {
    var seen = 0;
    for (final id in faces.keys) {
      for (final state in duoStates) {
        final k = scene(id);
        final show = DuoStateShow(state, nature: duoNatures[id]);
        var was = false;
        for (var i = 0; i < state.turn * 3; i++) {
          final at = show.frame;
          show.tick();
          if (show.quirk != null) {
            expect(state.habit, isNotNull, reason: state.id);
          }
          if (was && show.quirk == null) {
            seen++;
            expect(show.frame, at, reason: id);
            expect(
              same(
                k,
                () => show.paint(k),
                () => state.paint(k, at, beat: at + DuoQuirk.frames),
              ),
              isTrue,
              reason: '$id, ${state.id}',
            );
            expect(k.mood, isNull, reason: id);
          }
          was = show.quirk != null;
        }
      }
    }
    expect(seen, greaterThanOrEqualTo(faces.length));
  });

  test('parado há um tempo, conta a história que é só dele', () {
    final still = state('parado'), nature = duoNatures['dragao']!;
    final show = DuoStateShow(still, nature: nature);
    var told = 0;
    for (var i = 0; i < still.turn * 20; i++) {
      show.tick();
      if (show.tale != null) {
        told++;
      } else if (told > 0) {
        break;
      }
    }
    expect(told, nature.tales.first.frames);
    final busy = DuoStateShow(state('trabalhando'), nature: nature);
    for (var i = 0; i < 4000; i++) {
      busy.tick();
      expect(busy.tale, isNull);
    }
  });
}
