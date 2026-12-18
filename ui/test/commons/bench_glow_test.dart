import 'package:egeon_deck/commons/widgets/bench_glow.dart';
import 'package:egeon_deck/commons/widgets/web_surface.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// O motor do macOS tira das platform views (prévia web, nó web) o clique e a
/// rolagem onde a pintura de cima cobre. O brilho fica por cima do conteúdo da
/// bancada: cada desenho dele tem de ficar recortado numa faixa da borda.
/// Os recortes sob os quais o brilho desenha cada `drawPath`/`drawRRect`.
List<Rect> drawnClips(GlowPainter painter, Size size) {
  final canvas = TestRecordingCanvas();
  painter.paint(canvas, size);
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
  return drawn;
}

void main() {
  test('o brilho só desenha em faixas da borda; o miolo fica livre', () {
    const size = Size(1720, 1366);
    final drawn = drawnClips(GlowPainter(const Color(0xff4d8eff)), size);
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

  test('a página nativa debaixo da borda fica de fora: a barra de rolagem '
      'dela recebe o mouse', () {
    const size = Size(1720, 1366);
    // A prévia ao lado do canvas: 12 px da borda direita da moldura.
    const page = Rect.fromLTRB(808, 92, 1708, 1324);
    final drawn = drawnClips(
      GlowPainter(const Color(0xff4d8eff), holes: const [page]),
      size,
    );
    for (final clip in drawn) {
      expect(clip.overlaps(page), isFalse, reason: '$clip cobre a página');
    }
    // O resto da faixa da direita continua: em cima, embaixo e o vão de 12 px.
    expect(
      drawn,
      containsAll(const [
        Rect.fromLTRB(1688, 32, 1720, 92),
        Rect.fromLTRB(1688, 1324, 1720, 1334),
        Rect.fromLTRB(1708, 92, 1720, 1324),
      ]),
    );
  });

  test('pieces tira o buraco e deixa o resto do retângulo', () {
    const r = Rect.fromLTRB(0, 0, 100, 100);
    const hole = Rect.fromLTRB(20, 30, 60, 70);
    final out = GlowPainter.pieces(const [r], const [hole]);
    final area = out.fold<double>(0, (a, p) => a + p.width * p.height);
    expect(area, 100 * 100 - 40 * 40);
    for (final p in out) {
      expect(p.overlaps(hole), isFalse);
    }
    expect(GlowPainter.pieces(const [r], const []), [r]);
  });

  testWidgets('NativeWebArea publica o retângulo global da página e o tira '
      'ao sair', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Padding(
          padding: EdgeInsets.only(left: 100, top: 50),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              height: 200,
              child: NativeWebArea(child: SizedBox.expand()),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(nativeWebRects.value, [const Rect.fromLTWH(100, 50, 300, 200)]);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(nativeWebRects.value, isEmpty);
  });
}
