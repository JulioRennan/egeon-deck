import 'dart:math';
import 'dart:typed_data';

import 'pixel_canvas.dart';
import 'pixel_props.dart';
import 'pixel_sprite.dart';

enum PoseEyes {
  open,
  closed,
  happy,
  crossed,
  left(-3, 0),
  right(3, 0),
  up(0, -3),
  down(0, 2);

  const PoseEyes([this.dx = 0, this.dy = 0]);

  /// Para onde o olho aberto vai.
  final int dx, dy;
}

enum PoseGlyph {
  bang(['##', '##', '##', '##', '..', '##'], 5),
  zed(['#####', '...#.', '..#..', '.#...', '#####'], 3),
  dot1(['##......', '##......'], 4),
  dot2(['##.##...', '##.##...'], 4),
  dot3(['##.##.##', '##.##.##'], 4);

  const PoseGlyph(this.rows, this.cell);

  final List<String> rows;

  /// Os pixels de cada quadrado: maior que o do desenho, senão some a 40 px.
  final int cell;
}

/// Um quadro descrito por números: o que muda no desenho parado. Tudo em
/// pixels do PNG; o desenho anda de 2 em 2, que é o pixel da arte.
class PixelPose {
  const PixelPose({
    this.lift = 0,
    this.squash = 0,
    this.lean = 0,
    this.zoom = 1,
    this.toolTurn = 0,
    this.toolShift = (0, 0),
    this.toolGlow = 0,
    this.orbit,
    this.eyes = PoseEyes.open,
    this.glyph,
    this.glyphAt = (0, 0),
    this.sparks = 0,
    this.sparksFromTool = true,
    this.wave,
    this.glitch = 0,
    this.dissolve = 0,
    this.tint = 0,
    this.gray = 0,
    this.alpha = 1,
    this.props = const [],
  });

  /// Quanto ele sobe do chão.
  final int lift;

  /// Quanto ele encolhe na altura; negativo estica.
  final int squash;

  /// Quanto a cabeça vai para o lado; o pé não sai do lugar.
  final int lean;

  /// Quanto ele chega perto da tela.
  final double zoom;

  /// A ferramenta: graus em volta da mão (horário), deslocamento e brilho.
  final double toolTurn;
  final (int, int) toolShift;
  final double toolGlow;

  /// O passo das luzes em volta dele, de 0 a 7: passam por trás e pela frente.
  final int? orbit;

  final PoseEyes eyes;
  final PoseGlyph? glyph;
  final (int, int) glyphAt;

  /// O passo da explosão de faíscas; 0, nenhuma.
  final int sparks;
  final bool sparksFromTool;

  /// Onde passa a faixa translúcida, de 0 (pé) a 1 (topo).
  final double? wave;

  /// A semente das fatias fora do lugar; 0, nenhuma.
  final int glitch;

  /// Quanto já virou pó, de 0 a 1.
  final double dissolve;

  /// Quanto da cor do estado e de cinza entra no desenho, de 0 a 1.
  final double tint;
  final double gray;
  final double alpha;

  /// Os objetos em cena, na ordem em que são pintados.
  final List<PixelProp> props;

  /// Poses iguais são desenhadas uma vez só.
  Object get key => (
    (lift, squash, lean, eyes, glyph, glyphAt, sparks),
    (sparksFromTool, wave, glitch, dissolve, tint, gray, alpha),
    (zoom, toolTurn, toolShift, toolGlow, orbit),
    // Lista não se compara por conteúdo.
    [for (final p in props) '${p.kind.index},${p.x},${p.y},${p.size},${p.beat}']
        .join(';'),
  );
}

const _size = PixelSprite.size;

/// Desenha [pose] de [sprite]. [tint] é a cor do estado, 0xAARRGGBB.
Uint8List renderPose(PixelSprite sprite, PixelPose pose, int tint) {
  final canvas = PixelCanvas(tint);
  void props(PropLayer layer) {
    for (final prop in pose.props) {
      if (prop.kind.layer == layer) drawProp(canvas, prop);
    }
  }

  final staged = pose.props.isNotEmpty && sprite.rig.shapes.isNotEmpty;
  final body = _withEyes(sprite, pose);
  final face = staged ? body : _withTool(sprite, body, pose);
  props(PropLayer.behind);
  _drawOrbit(canvas, sprite, pose, behind: true);
  // O confete sai de trás dele: na frente, tapava o rosto.
  if (pose.sparks > 0 && !pose.sparksFromTool) {
    _drawSparks(canvas, sprite, pose);
  }
  _drawBody(canvas, sprite, face, pose);
  props(PropLayer.table);
  // A mão trabalha por cima da bancada.
  if (staged) {
    final empty = Uint8List(sprite.rgba.length);
    _drawBody(canvas, sprite, _withTool(sprite, empty, pose), pose);
  }
  if (pose.sparks > 0 && pose.sparksFromTool) {
    _drawSparks(canvas, sprite, pose);
  }
  _drawOrbit(canvas, sprite, pose, behind: false);
  props(PropLayer.front);
  if (pose.glyph case final glyph?) {
    canvas.glyph(glyph, pose.glyphAt.$1, pose.glyphAt.$2);
  }
  return canvas.rgba;
}

void _drawBody(
  PixelCanvas canvas,
  PixelSprite sprite,
  Uint8List src,
  PixelPose pose,
) {
  final (left, top, right, bottom) = sprite.box;
  final height = bottom - top;
  // Chapéu alto não tem para onde subir: ele se encolhe no pulo em vez de
  // sair cortado.
  final squash = max(pose.squash, pose.lift - top);
  final scale = height / max(1, height - squash);
  // Do queixo para cima a cabeça vai inteira: inclinando linha a linha, os
  // olhos rasgavam. Sem olhos marcados, inclina o desenho todo.
  final neck = sprite.rig.eyes.isEmpty
      ? height
      : max(1, bottom - sprite.rig.eyes.first.$4 - 12);
  final center = (left + right) / 2;
  final out = canvas.rgba;
  final (tr, tg, tb) = (canvas.r, canvas.g, canvas.b);

  final pivotY = top + height * 0.6;
  for (var y = 0; y < _size; y++) {
    // De perto ele cresce em volta do peito, e a borda do card o corta.
    final py = pivotY + (y - pivotY) / pose.zoom;
    final fromGround = bottom - (py + pose.lift) - 0.5;
    final sy = (bottom - fromGround * scale).floor();
    if (sy < 0 || sy >= _size) continue;
    var shift = pixelSnap(pose.lean * min(1, fromGround / neck));
    if (pose.glitch > 0) {
      // Fatias de 8 linhas: umas poucas saem muito, o resto fica.
      final n = pixelNoise(0, y ~/ 8, pose.glitch);
      if (n > 0.55) shift += pixelSnap((n - 0.775) * 80);
    }
    for (var x = 0; x < _size; x++) {
      final dx = (x + 0.5 - shift - center) / pose.zoom;
      final sx = (center + dx).floor();
      if (sx < 0 || sx >= _size) continue;
      final from = (sy * _size + sx) * 4;
      final a = src[from + 3];
      if (a == 0) continue;

      var keep = pose.alpha;
      var toX = x, toY = y;
      if (pose.wave case final wave?) {
        // Faixa em xadrez: transparente sem virar borrão.
        final at = (fromGround / height - wave).abs();
        final odd = ((x ~/ pixelCell) + (y ~/ pixelCell)).isOdd;
        if (at < 0.13 || (at < 0.26 && odd)) keep *= 0.3;
      }
      if (pose.dissolve > 0) {
        // Some de cima para baixo; o quadrado sobe um pouco antes de sumir.
        final n = pixelNoise(x ~/ pixelCell, y ~/ pixelCell);
        final row = (y ~/ pixelCell) * pixelCell;
        final gone = pose.dissolve * 1.3 - (row - top) / height * 0.5 - n * 0.3;
        if (gone > 0.5) continue;
        if (gone > 0) {
          toY -= pixelSnap(gone * 40);
          toX += pixelSnap((n - 0.5) * gone * 32);
          if (toX < 0 || toX >= _size || toY < 0) continue;
        }
      }

      var r = src[from].toDouble();
      var g = src[from + 1].toDouble();
      var b = src[from + 2].toDouble();
      if (pose.gray > 0) {
        final l = 0.2126 * r + 0.7152 * g + 0.0722 * b;
        r += (l - r) * pose.gray;
        g += (l - g) * pose.gray;
        b += (l - b) * pose.gray;
      }
      if (pose.tint > 0) {
        r += (tr * a / 255 - r) * pose.tint;
        g += (tg * a / 255 - g) * pose.tint;
        b += (tb * a / 255 - b) * pose.tint;
      }
      final to = (toY * _size + toX) * 4;
      // Compõe sobre o que já está lá: a borda do PNG é larga e quase
      // transparente, e gravando por cima mordia o objeto de trás.
      final under = 1 - a * keep / 255;
      out[to] = (r * keep + out[to] * under).round();
      out[to + 1] = (g * keep + out[to + 1] * under).round();
      out[to + 2] = (b * keep + out[to + 2] * under).round();
      out[to + 3] = (a * keep + out[to + 3] * under).round();
    }
  }
}

bool _toolMoves(PixelSprite sprite, PixelPose pose) =>
    sprite.rig.shapes.isNotEmpty &&
    (pose.toolTurn != 0 ||
        pose.toolShift != (0, 0) ||
        pose.toolGlow != 0 ||
        pose.props.isNotEmpty);

/// Põe a ferramenta no lugar novo, por cima do corpo sem ela.
Uint8List _withTool(PixelSprite sprite, Uint8List body, PixelPose pose) {
  if (!_toolMoves(sprite, pose)) return body;
  final out = Uint8List.fromList(body);
  final tool = sprite.layers.$1;
  final (gx, gy) = sprite.rig.grip ?? sprite.rig.tool!;
  final (dx, dy) = pose.toolShift;
  final tip = sprite.rig.tool!;
  final angle = pose.toolTurn * pi / 180;
  final (c, s) = (cos(angle), sin(angle));
  for (var y = 0; y < _size; y++) {
    for (var x = 0; x < _size; x++) {
      final px = x - gx - dx, py = y - gy - dy;
      final sx = (gx + px * c + py * s).round();
      final sy = (gy - px * s + py * c).round();
      if (sx < 0 || sy < 0 || sx >= _size || sy >= _size) continue;
      final from = (sy * _size + sx) * 4;
      final a = tool[from + 3];
      // A borda suavizada, solta do corpo, viraria um halo.
      if (a < 128) continue;
      final to = (y * _size + x) * 4;
      // Brilha a ponta, não a mão que a segura.
      final far = sqrt(pow(sx - tip.$1, 2) + pow(sy - tip.$2, 2));
      final glow = pose.toolGlow * (1.6 - far / 12).clamp(0.0, 1.0);
      for (var k = 0; k < 3; k++) {
        out[to + k] = (tool[from + k] + (a - tool[from + k]) * glow).round();
      }
      out[to + 3] = a;
    }
  }
  return out;
}

/// Onde está a ponta da ferramenta depois de mexida.
(double, double) _tip(PixelSprite sprite, PixelPose pose) {
  final (left, top, right, bottom) = sprite.box;
  final tool = sprite.rig.tool;
  if (tool == null) return ((left + right) / 2, (top + bottom) / 2);
  final (gx, gy) = sprite.rig.grip ?? tool;
  final angle = pose.toolTurn * pi / 180;
  final px = tool.$1 - gx, py = tool.$2 - gy;
  return (
    gx + pose.toolShift.$1 + px * cos(angle) - py * sin(angle),
    gy + pose.toolShift.$2 + px * sin(angle) + py * cos(angle) - pose.lift,
  );
}

void _drawOrbit(
  PixelCanvas canvas,
  PixelSprite sprite,
  PixelPose pose, {
  required bool behind,
}) {
  final orbit = pose.orbit;
  if (orbit == null) return;
  final (x, y) = _tip(sprite, pose);
  // Em volta do que ele segura, ou dele inteiro.
  final wide = sprite.rig.tool == null;
  for (var i = 0; i < 6; i++) {
    final angle = 2 * pi * (i / 6 + orbit / 8 / 3);
    if ((sin(angle) < 0) != behind) continue;
    canvas.cross(
      pixelSnap(x + cos(angle) * (wide ? 54 : 24) - 2),
      pixelSnap(y + sin(angle) * (wide ? 18 : 9) - 2),
      light: i.isEven,
      small: i % 3 != 0,
    );
  }
}

/// As faíscas saem do que ele tem na mão, ou do meio do corpo, em cruzinhas
/// como as que alguns retratos já têm.
void _drawSparks(PixelCanvas canvas, PixelSprite sprite, PixelPose pose) {
  final (left, top, right, bottom) = sprite.box;
  final (cx, cy) = pose.sparksFromTool
      ? _tip(sprite, pose)
      : ((left + right) / 2, (top + bottom) / 2);
  final count = pose.sparksFromTool ? 5 : 10;
  for (var i = 0; i < count; i++) {
    final angle = 2 * pi * (i + pixelNoise(i, count) * 0.6) / count;
    final reach = pose.sparksFromTool ? 9 * pose.sparks : 36 + 8 * pose.sparks;
    final far = reach * (0.75 + 0.5 * pixelNoise(i, 7));
    canvas.cross(
      pixelSnap(cx + cos(angle) * far - 1),
      pixelSnap(cy + sin(angle) * far * 0.8 - 1),
      light: i.isEven,
      small: pose.sparks > 2,
    );
  }
}

/// O rosto com outros olhos: tapa os abertos com a pele do lado e desenha os
/// novos com a cor deles.
Uint8List _withEyes(PixelSprite sprite, PixelPose pose) {
  final eyes = pose.eyes;
  final src = _toolMoves(sprite, pose) ? sprite.layers.$2 : sprite.rgba;
  if (eyes == PoseEyes.open || sprite.rig.eyes.isEmpty) return src;
  final out = Uint8List.fromList(src);
  void put(int x, int y, List<int> color) {
    if (x < 0 || y < 0 || x >= _size || y >= _size) return;
    out.setAll((y * _size + x) * 4, color);
  }

  List<int> at(int x, int y) =>
      Uint8List.sublistView(src, (y * _size + x) * 4, (y * _size + x) * 4 + 4);

  for (final (left, top, right, bottom) in sprite.rig.eyes) {
    final ink = at((left + right) ~/ 2, (top + bottom) ~/ 2);
    // Um pixel a mais de cada lado: o contorno do olho é suavizado.
    for (var y = top - 1; y < bottom + 1; y++) {
      final skinLeft = at(left - 3, y), skinRight = at(right + 2, y);
      for (var x = left - 1; x < right + 1; x++) {
        put(x, y, x < (left + right) / 2 ? skinLeft : skinRight);
      }
    }
    void dot(int x, int y) {
      for (var i = 0; i < pixelDot * pixelDot; i++) {
        put(x + i % pixelDot, y + i ~/ pixelDot, ink);
      }
    }

    final mid = (left + right) ~/ 2 - 1;
    final low = bottom - 3;
    switch (eyes) {
      case PoseEyes.open:
        break;
      case PoseEyes.closed:
        for (var x = -2; x <= 2; x += 2) {
          dot(mid + x, low);
        }
      case PoseEyes.happy:
        dot(mid - 2, low);
        dot(mid, low - 2);
        dot(mid + 2, low);
      case PoseEyes.crossed:
        for (final (x, y) in const [
          (-2, -4),
          (2, -4),
          (0, -2),
          (-2, 0),
          (2, 0),
        ]) {
          dot(mid + x, low + y);
        }
      case PoseEyes.left || PoseEyes.right || PoseEyes.up || PoseEyes.down:
        for (var y = top; y < bottom; y++) {
          for (var x = left; x < right; x++) {
            put(x + eyes.dx, y + eyes.dy, at(x, y));
          }
        }
    }
  }
  return out;
}
