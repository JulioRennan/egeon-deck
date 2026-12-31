import 'dart:convert';
import 'dart:math';

import 'package:egeon_deck/commons/utils/agent_avatar.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/avatar_rigs.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_clip.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_pose.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_props.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/pixel_sprite.dart';
import 'package:egeon_deck/commons/utils/pixel_motion/story_hand.dart';
import 'package:egeon_deck/commons/widgets/eg/status.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/avatar_pixels.dart';

const tint = 0xFFE8912D;

int opaque(Uint8List rgba) {
  var n = 0;
  for (var i = 3; i < rgba.length; i += 4) {
    if (rgba[i] > 127) n++;
  }
  return n;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('os 56 retratos se mexem em todos os estados', () async {
    for (final name in agentAvatars.keys) {
      final sprite = await readSprite(name);
      for (final status in Status.values) {
        final baked = bakeClip(sprite, clipOf(status, sprite.rig), tint);
        final first = baked.frames.first;
        expect(
          baked.frames.skip(1).any((f) => !listEquals(f, first)),
          isTrue,
          reason: '$name parado em ${status.name}',
        );
        expect(
          baked.frameOf,
          hasLength(clipOf(status, sprite.rig).poses.length),
        );
      }
    }
  });

  test('cada estado tem uma animação só dele', () async {
    final sprite = await readSprite('mago');
    final clips = {
      for (final s in Status.values)
        s: bakeClip(sprite, clipOf(s, sprite.rig), tint),
    };
    for (final a in Status.values) {
      for (final b in Status.values) {
        if (a.index >= b.index) continue;
        final other = clips[b]!.frames;
        expect(
          clips[a]!.frames.any((f) => !other.any((g) => listEquals(f, g))),
          isTrue,
          reason: '${a.name} não tem nenhum quadro que ${b.name} não tenha',
        );
      }
    }
  });

  test('o mesmo pedido dá os mesmos bytes', () async {
    final sprite = await readSprite('slime');
    for (final status in Status.values) {
      final a = bakeClip(sprite, clipOf(status, sprite.rig), tint);
      final b = bakeClip(sprite, clipOf(status, sprite.rig), tint);
      expect(a.frameOf, b.frameOf);
      for (final (i, frame) in a.frames.indexed) {
        expect(listEquals(frame, b.frames[i]), isTrue);
      }
    }
  });

  test('a pose neutra é o PNG, pixel por pixel', () async {
    for (final name in ['mago', 'bruxa', 'golem', 'oraculo']) {
      final sprite = await readSprite(name);
      expect(
        listEquals(renderPose(sprite, const PixelPose(), tint), sprite.rgba),
        isTrue,
        reason: name,
      );
    }
  });

  test(
    'terminou e falhou seguem respirando; encerrado deixa só a sombra',
    () async {
      final sprite = await readSprite('mago');
      for (final status in [Status.success, Status.danger]) {
        final clip = clipOf(status, sprite.rig);
        final rest = clip.restFrom!;
        final length = clip.poses.length;
        final late = {
          for (var i = 0; i < length; i++)
            clip.indexAt(clip.step * (length * 3 + i)),
        };
        expect(late, {for (var i = rest; i < length; i++) i});
      }

      final dead = bakeClip(sprite, clipOf(Status.dead, sprite.rig), tint);
      expect(opaque(dead.frames[dead.frameOf[11]]), 0, reason: 'tudo virou pó');
      final shadow = dead.frames[dead.frameOf.last];
      expect(opaque(shadow), 0);
      expect(shadow.any((v) => v > 0), isTrue);
    },
  );

  test('chapéu alto não sai cortado no pulo', () async {
    final sprite = await readSprite('bruxa');
    // O chapéu começa a 3 px do topo, e o pulo é de 14.
    final jump = PixelSprite(
      renderPose(sprite, const PixelPose(lift: 14), tint),
    );
    expect(jump.box.$2, lessThanOrEqualTo(2));
    expect(jump.box.$4, sprite.box.$4 - 14);
    // O topo do chapéu continua estreito: cortado, a linha de cima seria larga.
    int widthAt(Uint8List p, int y) => [
      for (var x = 0; x < 128; x++)
        if (p[(y * 128 + x) * 4 + 3] > 127) x,
    ].length;
    expect(widthAt(jump.rgba, jump.box.$2), lessThan(20));
  });

  test('o alfa continua multiplicado: nenhuma cor passa do alfa', () async {
    final sprite = await readSprite('d-ferreiro');
    for (final status in Status.values) {
      for (final frame in bakeClip(
        sprite,
        clipOf(status, sprite.rig),
        tint,
      ).frames) {
        for (var i = 0; i < frame.length; i += 4) {
          final a = frame[i + 3] + 1;
          if (frame[i] > a || frame[i + 1] > a || frame[i + 2] > a) {
            fail('${status.name}: cor acima do alfa no byte $i');
          }
        }
      }
    }
  });

  test(
    'todo retrato tem marcação, e os olhos caem dentro do desenho',
    () async {
      expect(avatarRigs.keys.toSet(), agentAvatars.keys.toSet());
      for (final MapEntry(key: name, value: rig) in avatarRigs.entries) {
        expect(rig.eyes, hasLength(name == 'oraculo' ? 0 : 2), reason: name);
        final sprite = await readSprite(name);
        for (final (left, top, right, bottom) in rig.eyes) {
          final at = ((top + bottom) ~/ 2 * 128 + (left + right) ~/ 2) * 4;
          expect(sprite.rgba[at + 3], greaterThan(240), reason: name);
        }
      }
    },
  );

  test('cada retrato tem a sua história, e ninguém repete a de outro', () {
    final stories = {
      for (final rig in avatarRigs.values)
        [
          for (final pose in clipOf(Status.running, rig).poses) pose.key,
        ].toString(),
    };
    expect(stories, hasLength(avatarRigs.length));
    // `conjure` é de quem não tem marcação: os itens das skills.
    final crafts = [for (final rig in avatarRigs.values) rig.craft];
    expect(crafts.toSet(), {...Craft.values}..remove(Craft.conjure));
    expect(crafts, hasLength(crafts.toSet().length));
  });

  group('histórias de trabalho', () {
    test('têm uns 4 segundos ou mais e cabem na textura', () {
      for (final MapEntry(key: name, value: rig) in avatarRigs.entries) {
        final clip = clipOf(Status.running, rig);
        expect(clip.poses.length, greaterThan(40), reason: name);
        // 64 quadros de 128 dão uma folha de 8192, o teto das placas antigas.
        expect(
          {for (final pose in clip.poses) pose.key}.length,
          lessThanOrEqualTo(64),
          reason: name,
        );
      }
    });

    test('a ponta da ferramenta nunca some do quadro', () {
      for (final MapEntry(key: name, value: rig) in avatarRigs.entries) {
        if (rig.shapes.isEmpty) continue;
        for (final (i, pose) in clipOf(Status.running, rig).poses.indexed) {
          final (dx, dy) = pose.toolShift;
          final (gx, gy) = rig.grip!;
          final px = rig.tool!.$1 - gx, py = rig.tool!.$2 - gy;
          final a = pose.toolTurn * pi / 180;
          final x = gx + dx + px * cos(a) - py * sin(a);
          final y = gy + dy + px * sin(a) + py * cos(a) - pose.lift;
          expect(x, inInclusiveRange(0, 127), reason: '$name, passo $i');
          expect(y, inInclusiveRange(0, 127), reason: '$name, passo $i');
        }
      }
    });

    test('os olhos nunca somem num clarão', () async {
      // Nada pisca: nenhum quadro cobre o retrato inteiro.
      for (final name in avatarRigs.keys) {
        final sprite = await readSprite(name);
        final baked = bakeClip(
          sprite,
          clipOf(Status.running, sprite.rig),
          tint,
        );
        for (final frame in baked.frames) {
          var white = 0;
          for (var i = 0; i < frame.length; i += 4) {
            if (frame[i] > 250 && frame[i + 1] > 245 && frame[i + 2] > 230) {
              white++;
            }
          }
          expect(white, lessThan(128 * 128 ~/ 4), reason: name);
        }
      }
    });

    test('o corpo não morde o que está atrás dele', () async {
      final sprite = await readSprite('patrulheira');
      final blank = PixelSprite(Uint8List(128 * 128 * 4));
      const pose = PixelPose(
        props: [(kind: PropKind.night, x: 64, y: 64, size: 62, beat: 10)],
      );
      final behind = renderPose(blank, pose, tint);
      final whole = renderPose(sprite, pose, tint);
      for (var i = 3; i < whole.length; i += 4) {
        if (behind[i] == 255) {
          expect(whole[i], greaterThan(250), reason: 'byte $i');
        }
      }
    });

    test('quadros iguais são desenhados uma vez só', () async {
      for (final name in const ['maestro', 'druida', 'mago', 'orc']) {
        final sprite = await readSprite(name);
        final frames = bakeClip(
          sprite,
          clipOf(Status.running, sprite.rig),
          tint,
        ).frames;
        // Um ou outro coincide (um golpe que não mexe nada); nunca vários.
        final distinct = {for (final f in frames) base64Encode(f)}.length;
        expect(frames.length - distinct, lessThan(4), reason: name);
      }
    });

    test('ninguém treme: cabeça e mão não trocam de lado a cada passo', () {
      final shaking = <String>[];
      for (final MapEntry(key: name, value: rig) in avatarRigs.entries) {
        final poses = clipOf(Status.running, rig).poses;
        for (final (what, value) in <(String, Object Function(PixelPose))>[
          ('cabeça', (p) => p.lean),
          ('altura', (p) => p.lift),
          ('corpo', (p) => p.squash),
          ('giro da mão', (p) => p.toolTurn),
          ('mão', (p) => p.toolShift),
          ('olhos', (p) => p.eyes),
        ]) {
          for (var i = 3; i < poses.length; i++) {
            final [a, b, c, d] = [
              for (var k = i - 3; k <= i; k++) value(poses[k]),
            ];
            if (a == c && b == d && a != b) {
              shaking.add('$name, passo $i: $what');
            }
          }
        }
      }
      expect(shaking, isEmpty);
    });

    test('canhoto só nos ofícios conferidos', () {
      for (final MapEntry(key: name, value: rig) in avatarRigs.entries) {
        if (StoryHand(rig).flip) {
          expect(StoryHand.mirrored, contains(rig.craft), reason: name);
        }
      }
    });

    test('o canhoto recebe a cena espelhada', () {
      // O mago segura à esquerda: o familiar nasce do lado livre.
      final xs = [
        for (final pose in clipOf(Status.running, avatarRigs['mago']!).poses)
          for (final prop in pose.props)
            if (prop.kind == PropKind.familiar) prop.x,
      ];
      expect(xs, isNotEmpty);
      expect(xs.every((x) => x > 64), isTrue);
    });
  });

  test('a ferramenta sai do lugar sem deixar outra para trás', () async {
    // A batuta passa por cima do vazio: levada para longe, nada fica lá.
    final sprite = await readSprite('maestro');
    final moved = renderPose(
      sprite,
      const PixelPose(toolShift: (-60, 0)),
      tint,
    );
    final (x, y) = sprite.rig.tool!;
    expect(sprite.rgba[(y * 128 + x) * 4 + 3], greaterThan(128));
    for (var dy = -3; dy <= 3; dy++) {
      for (var dx = -3; dx <= 3; dx++) {
        // O PNG tem um alfa de 1 ou 2 em volta, que não se vê.
        expect(moved[((y + dy) * 128 + x + dx) * 4 + 3], lessThan(8));
      }
    }
  });

  test(
    'tentando de novo não desmancha ninguém: o rosto fica inteiro',
    () async {
      final sprite = await readSprite('d-ferreiro');
      final clip = clipOf(Status.retrying, sprite.rig);
      final baked = bakeClip(sprite, clip, tint);
      // A testa, acima da fumaça e na frente das setas.
      for (final (i, frame) in baked.frameOf.indexed) {
        for (var x = 56; x < 68; x++) {
          expect(
            baked.frames[frame][(48 * 128 + x) * 4 + 3],
            greaterThan(240),
            reason: 'passo $i',
          );
        }
      }
      expect(
        clip.poses.expand((p) => p.props).map((p) => p.kind),
        containsAll([PropKind.smoke, PropKind.again]),
      );
    },
  );

  test('os itens das skills passam pelo mesmo motor, sem marcação', () async {
    final sprite = await readSprite('adaga', folder: 'skill_items');
    for (final status in Status.values) {
      expect(
        bakeClip(sprite, clipOf(status, sprite.rig), tint).frames.length,
        greaterThan(1),
      );
    }
  });

  test('o que toca uma vez para na última pose; o resto dá a volta', () {
    const once = PixelClip([PixelPose(), PixelPose(lift: 2)], loops: false);
    const loop = PixelClip([PixelPose(), PixelPose(lift: 2)]);
    Duration ms(int v) => Duration(milliseconds: v);
    expect(once.indexAt(ms(99)), 0);
    expect(once.endedAt(ms(99)), isFalse);
    expect(once.indexAt(ms(5000)), 1);
    expect(once.endedAt(ms(100)), isTrue);
    expect(loop.indexAt(ms(200)), 0);
    expect(loop.endedAt(ms(5000)), isFalse);
    for (final craft in Craft.values) {
      for (final status in Status.values) {
        final clip = clipOf(status, SpriteRig(craft: craft));
        expect(clip.still, inInclusiveRange(0, clip.last), reason: status.name);
      }
    }
  });
}
