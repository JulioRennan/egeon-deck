import 'package:egeon_deck/commons/widgets/eg/eg_icon.dart';

import 'dart:io';

import 'package:egeon_deck/commons/widgets/eg/icon_set.dart';
import 'package:egeon_deck/commons/widgets/eg/svg_path.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/eg_host.dart';
import '../../support/icons.dart';

void main() {
  group('parseSvgPath', () {
    test('relativos e absolutos chegam no mesmo ponto', () {
      final a = parseSvgPath('M2 2L6 2L6 6z').getBounds();
      final b = parseSvgPath('M2 2h4v4z').getBounds();
      expect(a, b);
      expect(a.width, 4);
    });

    test('H e V, números colados e sinal como separador', () {
      final bounds = parseSvgPath('M3.5 8h9M8 3.5v9').getBounds();
      expect(bounds.left, 3.5);
      expect(bounds.right, 12.5);
      expect(bounds.top, 3.5);
      expect(bounds.bottom, 12.5);
      expect(parseSvgPath('M3 8.5l3 3 6-6.5').getBounds().right, 12);
    });

    test('arco chega no ponto final e fecha uma meia-volta', () {
      final bounds = parseSvgPath('M2 8a6 6 0 0 1 12 0').getBounds();
      expect(bounds.left, closeTo(2, 1e-6));
      expect(bounds.right, closeTo(14, 1e-6));
      expect(bounds.top, closeTo(2, 1e-3));
    });

    test('comando repetido sem letra (M com pares seguintes é linha)', () {
      final bounds = parseSvgPath('M1 1 5 1 5 5').getBounds();
      expect(bounds.right, 5);
      expect(bounds.bottom, 5);
    });

    test('a rotação do arco é em graus, como o SVG', () {
      // Corda horizontal de 8: com raios 8×3 o arco sobe pouco; girado em 90°
      // o raio de 8 passa a ser o vertical e o arco sobe muito mais.
      final flat = parseSvgPath('M2 8a8 3 0 0 1 8 0').getBounds();
      final turned = parseSvgPath('M2 8a8 3 90 0 1 8 0').getBounds();
      expect(turned.height, greaterThan(flat.height + 2));
    });

    test('comando desconhecido é erro', () {
      expect(() => parseSvgPath('M1 1X'), throwsFormatException);
    });

    test('com raio, o canto entre retas encurta e o resto fica', () {
      final sharp = parseSvgPath('M0 0H10V10H0Z');
      final round = parseSvgPath('M0 0H10V10H0Z', corner: 2);
      expect(round.getBounds(), sharp.getBounds());
      for (final corner in const [
        Offset(0.2, 0.2),
        Offset(9.8, 0.2),
        Offset(9.8, 9.8),
        Offset(0.2, 9.8),
      ]) {
        expect(sharp.contains(corner), isTrue);
        expect(round.contains(corner), isFalse, reason: '$corner');
      }
      expect(round.contains(const Offset(5, 0.2)), isTrue);
    });

    test('com raio, a ponta solta e a curva não mudam', () {
      final line = parseSvgPath('M2 2H8', corner: 2).getBounds();
      expect((line.left, line.right), (2, 8));
      const curve = 'M2 8a6 6 0 0 1 12 0';
      expect(
        parseSvgPath(curve, corner: 2).getBounds(),
        parseSvgPath(curve).getBounds(),
      );
    });

    test('depois do z, o trecho sem M parte do começo do contorno', () {
      final bounds = parseSvgPath('M2 2H6V6ZL2 9').getBounds();
      expect(bounds.bottom, 9);
      expect(bounds.left, 2);
    });
  });

  group('o icons.json', () {
    final source = File(iconsFile).readAsStringSync();
    tearDown(() => EgIconSet.use(source));

    test('tem um desenho para cada ícone, e nenhum sobrando', () {
      final names = [for (final icon in EgIcons.all) icon.name];
      expect(names.toSet().length, names.length);
      expect(EgIconSet.current.names.toSet(), names.toSet());
    });

    test('todo desenho cabe na grade, com folga para o traço', () {
      final set = EgIconSet.current;
      for (final icon in EgIcons.all) {
        // `getBounds` de um arco conta os pontos de controle, que ficam fora
        // do desenho: aqui vale por onde o traço passa.
        for (final metric in set.shapeOf(icon)!.path.computeMetrics()) {
          for (var at = 0.0; at <= metric.length; at += 0.25) {
            final p = metric.getTangentForOffset(at)!.position;
            expect(p.dx, inInclusiveRange(1, set.grid - 1), reason: icon.name);
            expect(p.dy, inInclusiveRange(1, set.grid - 1), reason: icon.name);
          }
        }
      }
    });

    test('o traço cresce com o tamanho, sem saltos', () {
      final set = EgIconSet.current;
      final strokes = [
        for (final px in [8.0, 12.0, 14.0, 16.0, 20.0, 40.0]) set.strokeFor(px),
      ];
      expect(strokes, orderedEquals([...strokes]..sort()));
      expect(set.strokeFor(16), set.sizeOf(EgIconSize.md).stroke);
    });

    test('o arquivo da pessoa muda só o que traz', () {
      EgIconSet.use(
        source,
        custom:
            '{"sizes": {"lg": {"px": 24, "stroke": 2}}, '
            '"icons": {"plus": "M2 2H22"}}',
      );
      final set = EgIconSet.current;
      expect(EgIconSize.lg.px, 24);
      expect(EgIconSize.md.px, 16);
      expect(set.shapeOf(EgIcons.plus)!.path.getBounds().width, 20);
      expect(set.shapeOf(EgIcons.minus), isNotNull);
    });

    test('o arquivo inválido não derruba: fica o de fábrica, com aviso', () {
      for (final custom in [
        'nada disso',
        '[]',
        '{"grid": 0}',
        '{"icons": {"plus": "M2 2X"}}',
        '{"icons": {"plus": 3}}',
        '{"sizes": {"md": {"px": -1, "stroke": 1}}}',
      ]) {
        Object? refused;
        EgIconSet.use(source, custom: custom, onInvalid: (e) => refused = e);
        expect(refused, isNotNull, reason: custom);
        expect(EgIconSize.md.px, 16, reason: custom);
        expect(EgIconSet.current.shapeOf(EgIcons.plus), isNotNull);
      }
    });

    testWidgets('EgIcon desenha todos em todos os tamanhos', (tester) async {
      for (final size in EgIconSize.values) {
        await tester.pumpWidget(
          egHost(
            Wrap(
              children: [for (final i in EgIcons.all) EgIcon(i, size: size)],
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(EgIcon).first), Size.square(size.px));
      }
    });
  });
}
