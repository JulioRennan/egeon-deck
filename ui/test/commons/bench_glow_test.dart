import 'package:egeon_deck/commons/widgets/bench_glow.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// O motor do macOS tira das platform views (prévia web, nó web) o clique e a
/// rolagem onde a pintura de cima cobre. O brilho fica por cima do conteúdo da
/// bancada: cada desenho dele tem de ficar recortado numa faixa da borda.
void main() {
  test('o brilho só desenha em faixas da borda; o miolo fica livre', () {
    const size = Size(1720, 1366);
    final canvas = TestRecordingCanvas();
    GlowPainter(const Color(0xff4d8eff)).paint(canvas, size);

    final clips = <Rect?>[];
    Rect? clip;
    final drawn = <Rect>[];
    for (final call in canvas.invocations) {
      switch (call.invocation.memberName) {
        case #save:
          clips.add(clip);
        case #restore:
          clip = clips.removeLast();
        case #clipRect:
          final r = call.invocation.positionalArguments.first as Rect;
          clip = clip?.intersect(r) ?? r;
        case #drawPath || #drawRRect:
          expect(clip, isNotNull, reason: 'desenho sem recorte cobre tudo');
          drawn.add(clip!);
      }
    }
    expect(drawn, hasLength(8), reason: 'brilho e fio em quatro faixas');
    final inner = (Offset.zero & size).deflate(GlowPainter.reach);
    for (final band in drawn) {
      expect(band.overlaps(inner), isFalse, reason: '$band entra no miolo');
    }
    // As faixas não se sobrepõem: o canto não pinta duas vezes.
    final bands = GlowPainter.bands(size);
    for (var i = 0; i < bands.length; i++) {
      for (var j = i + 1; j < bands.length; j++) {
        expect(bands[i].overlaps(bands[j]), isFalse);
      }
    }
  });
}
