import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_tokens.dart';
import '../utils/bench_identity.dart';
import 'eg/motion.dart';
import 'web_surface.dart';

/// A cor da bancada por dentro de uma área: o fio da borda e o brilho que entra
/// dela. Trocar de bancada troca a cor, em 200 ms. É a moldura do conteúdo no
/// canvas; no chat, só a conversa (a lista de conversas fica de fora).
class BenchGlow extends StatelessWidget {
  const BenchGlow({
    required this.colorName,
    this.radius = 15,
    this.corners,
    super.key,
  });

  /// O nome gravado pelo core (`blue`, `sand`…); ver [BenchIdentity].
  final String? colorName;
  final double radius;

  /// Cantos diferentes entre si (a conversa do chat só arredonda o de cima à
  /// esquerda); presentes, vencem [radius].
  final BorderRadius? corners;

  @override
  Widget build(BuildContext context) {
    final color = BenchIdentity.of(colorName).color(context.eg);
    return IgnorePointer(
      child: TweenAnimationBuilder<Color?>(
        tween: ColorTween(end: color),
        duration: egDuration(context, EgeonMotion.base),
        builder: (context, value, _) => BenchGlowPaint(
          color: value ?? color,
          radius: radius,
          corners: corners,
        ),
      ),
    );
  }
}

/// A pintura do [BenchGlow]: o brilho com as páginas nativas ao vivo ([nativeWebRects]) de fora, no
/// espaço dele na hora de pintar: a posição dele e a delas mudam sem aviso
/// uma à outra.
class BenchGlowPaint extends LeafRenderObjectWidget {
  const BenchGlowPaint({
    required this.color,
    required this.radius,
    this.corners,
    super.key,
  });

  final Color color;
  final double radius;
  final BorderRadius? corners;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderGlow(color, radius, corners);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderGlow renderObject,
  ) => renderObject
    ..color = color
    ..radius = radius
    ..corners = corners;
}

class RenderGlow extends RenderBox {
  RenderGlow(this._color, this._radius, this._corners);

  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  double _radius;
  set radius(double value) {
    if (value == _radius) return;
    _radius = value;
    markNeedsPaint();
  }

  BorderRadius? _corners;
  set corners(BorderRadius? value) {
    if (value == _corners) return;
    _corners = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    nativeWebRects.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    nativeWebRects.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final bounds = Offset.zero & size;
    final toLocal = getTransformTo(null)..invert();
    final holes = [
      for (final global in nativeWebRects.value)
        if (MatrixUtils.transformRect(toLocal, global) case final local
            when local.overlaps(bounds))
          local,
    ];
    final canvas = context.canvas
      ..save()
      ..translate(offset.dx, offset.dy);
    GlowPainter(
      _color,
      radius: _radius,
      corners: _corners,
      holes: holes,
    ).paint(canvas, size);
    canvas.restore();
  }
}

/// O fio e o brilho de dentro da moldura, mais fortes que o v3 (que pede
/// fio a 18% e brilho a 14%): a pedido, a cor da bancada marca bem a borda.
class GlowPainter extends CustomPainter {
  GlowPainter(
    this.color, {
    this.radius = 15,
    this.corners,
    this.holes = const [],
  });

  /// As páginas nativas ao vivo debaixo do brilho, que ele deixa de fora.
  final List<Rect> holes;

  final Color color;

  /// O raio da forma que o brilho contorna.
  final double radius;

  /// Os cantos um a um, quando não são iguais; vencem [radius].
  final BorderRadius? corners;

  static const edgeAlpha = 0.32;
  static const glowAlpha = 0.22;
  static const glowBlur = 32.0;

  /// Até onde o brilho entra: a 2σ do desfoque ele já está em ~0,5% de alfa.
  static const reach = glowBlur;

  /// Desenhado em quatro faixas da borda, cada uma com o seu recorte, e não
  /// numa forma só: o motor do macOS tira das platform views (a prévia web, o
  /// nó web) o clique e a rolagem em toda a área que a pintura de cima cobre,
  /// e o retângulo inteiro do brilho cobria a página toda.
  @override
  void paint(Canvas canvas, Size size) {
    final shape =
        corners?.toRRect(Offset.zero & size) ??
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    // O brilho: tudo o que está fora da forma, borrado para dentro dela.
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(glowBlur * 2)),
      Path()..addRRect(shape),
    );
    final glow = Paint()
      ..color = color.withValues(alpha: glowAlpha)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, glowBlur / 2);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color.withValues(alpha: edgeAlpha);
    for (final band in pieces(bands(size), holes)) {
      canvas.save();
      canvas.clipRect(band);
      canvas.save();
      canvas.clipRRect(shape);
      canvas.drawPath(outside, glow);
      canvas.restore();
      canvas.drawRRect(shape.deflate(0.5), edge);
      canvas.restore();
    }
  }

  /// As faixas da borda, sem sobrepor (o canto não pinta duas vezes): a de
  /// cima e a de baixo na largura toda, as dos lados entre elas.
  static List<Rect> bands(Size size) {
    final r = [reach, size.width / 2, size.height / 2].reduce(math.min);
    if (r <= 0) return const [];
    final w = size.width;
    final h = size.height;
    return [
      Rect.fromLTRB(0, 0, w, r),
      Rect.fromLTRB(0, h - r, w, h),
      if (h > 2 * r) ...[
        Rect.fromLTRB(0, r, r, h - r),
        Rect.fromLTRB(w - r, r, w, h - r),
      ],
    ];
  }

  /// [rects] sem as partes que caem em [holes]: até quatro pedaços por
  /// buraco (em cima, embaixo e os lados entre eles).
  static List<Rect> pieces(List<Rect> rects, List<Rect> holes) {
    var out = rects;
    for (final hole in holes) {
      out = [
        for (final r in out)
          if (!r.overlaps(hole))
            r
          else ...[
            if (hole.top > r.top)
              Rect.fromLTRB(r.left, r.top, r.right, hole.top),
            if (hole.bottom < r.bottom)
              Rect.fromLTRB(r.left, hole.bottom, r.right, r.bottom),
            if (hole.left > r.left)
              Rect.fromLTRB(
                r.left,
                math.max(r.top, hole.top),
                hole.left,
                math.min(r.bottom, hole.bottom),
              ),
            if (hole.right < r.right)
              Rect.fromLTRB(
                hole.right,
                math.max(r.top, hole.top),
                r.right,
                math.min(r.bottom, hole.bottom),
              ),
          ],
      ];
    }
    return [
      for (final r in out)
        if (!r.isEmpty) r,
    ];
  }

  @override
  bool shouldRepaint(GlowPainter old) =>
      old.color != color ||
      old.radius != radius ||
      old.corners != corners ||
      !listEquals(old.holes, holes);
}
