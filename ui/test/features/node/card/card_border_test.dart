import 'package:egeon_deck/features/node/card/presentation/widgets/card_border.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// O motor do macOS tira da página do nó web o clique e a rolagem no retângulo
/// de cada desenho feito por cima dela: nenhum pode passar da beirada.
void main() {
  for (final width in [1.0, 2.5]) {
    test('com traço $width, o miolo do card fica livre', () {
      const size = Size(720, 460);
      const radius = 12.0;
      final canvas = TestRecordingCanvas();
      CardBorder(
        const Color(0xffa4c2dc),
        radius: radius,
        width: width,
      ).paint(canvas, size);

      Rect? clip;
      final covered = <Rect>[];
      for (final call in canvas.invocations) {
        final args = call.invocation.positionalArguments;
        switch (call.invocation.memberName) {
          case #restore:
            clip = null;
          case #clipRect:
            clip = args.first as Rect;
          case #drawRect:
            covered.add(args.first as Rect);
          case #drawDRRect:
            expect(clip, isNotNull, reason: 'sem recorte cobre o card todo');
            covered.add(clip!);
        }
      }
      expect(covered, hasLength(8), reason: 'quatro lados e quatro cantos');
      final card = Offset.zero & size;
      final free = [
        Rect.fromLTRB(radius, width, size.width - radius, size.height - width),
        Rect.fromLTRB(width, radius, size.width - width, size.height - radius),
      ];
      for (final piece in covered) {
        expect(card.expandToInclude(piece), card);
        for (final inner in free) {
          expect(piece.overlaps(inner), isFalse, reason: '$piece no miolo');
        }
      }
    });
  }
}
