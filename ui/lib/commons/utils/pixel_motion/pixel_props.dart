import 'dart:math';
import 'dart:ui' show Color;

import '../../../theme/egeon_pixel_art.dart';
import 'pixel_benches.dart';
import 'pixel_canvas.dart';
import 'pixel_sets.dart';
import 'pixel_things.dart';

/// Onde o objeto entra: atrás dele, entre o corpo e a mão, ou na frente.
enum PropLayer { behind, table, front }

enum PropKind {
  anvil(PropLayer.table),

  /// A lâmina na bigorna; `size`, quanto já foi batida (0 a 6); `beat`, o calor
  /// (0 a 3).
  blade(PropLayer.table),

  /// A lâmina erguida pela tenaz, de ponta para cima.
  heldBlade(PropLayer.front),

  /// O bloco; `size`, quanto já foi aberto (0 a 6).
  stone(PropLayer.table),

  /// O caldeirão; `size`, a receita (0 ou 1); `beat`, as bolhas.
  cauldron(PropLayer.table),

  /// A concha, com a cuia em (x, y); `size`, a receita, ou -1 vazia.
  ladle(PropLayer.front),

  /// O cabo da concha que mexe, com a cuia dentro do caldo.
  stirrer(PropLayer.front),

  /// O que voa do golpe; `size`, 0 brasa ou 1 lasca de pedra; `beat`, 1 a 3.
  chips(PropLayer.front),

  /// O que pinga do frasco.
  drops(PropLayer.front),

  /// Fumaça; `size`, o tamanho; `beat`, a idade (0 a 5).
  smoke(PropLayer.front),

  /// O círculo mágico; `size`, o raio; `beat`, o giro.
  circle(PropLayer.behind),

  /// As duas setas do "de novo", na cor do estado; `size`, o raio; `beat`, o
  /// giro em graus.
  again(PropLayer.behind),

  /// A bola de luz; `size`, o raio.
  spark(PropLayer.front),

  /// O foguinho que atende ao feitiço.
  familiar(PropLayer.front),

  /// Um [Thing]; `size`, qual; `beat`, o lado de cada quadrado.
  thing(PropLayer.front),
  thingBehind(PropLayer.behind),

  // O que cada número quer dizer está na função de `pixel_benches.dart`.
  easel(PropLayer.table),

  /// A tela de costas: na frente de tudo, porque o pincel trabalha atrás dela.
  easelBack(PropLayer.front),
  sheet(PropLayer.table),
  machine(PropLayer.table),
  knit(PropLayer.table),
  thread(PropLayer.front),
  tangle(PropLayer.front),
  map(PropLayer.front),
  proof(PropLayer.front),
  stamp(PropLayer.front),
  bush(PropLayer.table),
  dial(PropLayer.table),
  spring(PropLayer.front),
  stand(PropLayer.table),
  staff(PropLayer.behind),
  tracks(PropLayer.table),
  lensEye(PropLayer.front),
  tale(PropLayer.behind),
  pipe(PropLayer.table),
  finder(PropLayer.front),
  flash(PropLayer.front),
  panel(PropLayer.front),
  wave(PropLayer.front),
  ball(PropLayer.front),
  plant(PropLayer.front),
  rain(PropLayer.front),
  rainbow(PropLayer.behind),
  breath(PropLayer.front),
  bubbles(PropLayer.behind),
  spores(PropLayer.front),
  constellation(PropLayer.behind),

  /// Um [Thing] em cima da bancada, com a ferramenta por cima dele.
  thingTable(PropLayer.table),

  // Ver `pixel_sets.dart`.
  tree(PropLayer.front),
  snow(PropLayer.front),
  portal(PropLayer.front),
  block(PropLayer.table),
  wire(PropLayer.behind),
  metronome(PropLayer.table),
  mural(PropLayer.behind),
  beaker(PropLayer.table),
  campfire(PropLayer.front),
  barrel(PropLayer.front),
  robot(PropLayer.table),
  wheel(PropLayer.table),
  loupe(PropLayer.front),
  fireflies(PropLayer.front),
  pile(PropLayer.table),

  /// O céu da visão; `size`, o raio; `beat`, as estrelas.
  night(PropLayer.behind),

  /// O olho que se abre; `size`, a abertura (0 a 3).
  eye(PropLayer.front),

  /// Um brilho em cruz; `size`, o braço.
  glint(PropLayer.front);

  const PropKind(this.layer);

  final PropLayer layer;
}

/// Um objeto de cena num quadro. Só números, como a pose: vai para outro
/// isolate, e dois iguais são o mesmo quadro.
typedef PixelProp = ({PropKind kind, int x, int y, int size, int beat});

typedef _Art = EgeonPixelArt;

void drawProp(PixelCanvas canvas, PixelProp prop) {
  final (kind: kind, :x, :y, :size, :beat) = prop;
  switch (kind) {
    case PropKind.anvil:
      _anvil(canvas, x, y);
    case PropKind.blade:
      final half = 14 + size * 2;
      final (dark, light) = _heat(beat);
      canvas
        ..rect(x - half - 2, y - 8, half * 2 + 4, 10, _Art.outline)
        ..rect(x - half, y - 6, half * 2, 6, dark)
        ..rect(x - half + 2, y - 6, half * 2 - 4, 2, light);
    case PropKind.heldBlade:
      _heldBlade(canvas, x, y, size, beat);
    case PropKind.stone:
      _stone(canvas, x, y, size);
    case PropKind.cauldron:
      _cauldron(canvas, x, y, size, beat);
    case PropKind.ladle:
      canvas
        ..line(x, y, x - 12, y + 40, 6, _Art.outline)
        ..line(x, y, x - 12, y + 40, 2, _Art.wood)
        ..disc(x, y, 9, 7, _Art.outline)
        ..disc(x, y, 7, 5, _Art.wood);
      if (size >= 0) canvas.disc(x, y - 1, 5, 3, _liquid(size).$1);
    case PropKind.stirrer:
      canvas
        ..line(x + 8, y - 26, x, y, 6, _Art.outline)
        ..line(x + 8, y - 26, x, y, 2, _Art.wood)
        ..disc(x, y + 1, 8, 3, _Art.outline);
    case PropKind.chips:
      for (var i = 0; i < 8; i++) {
        final a = pi + pi * (i + 0.5) / 8;
        final far = (6 + beat * 9) * (0.7 + 0.6 * pixelNoise(i, 41));
        final side = beat > 2 ? 2 : 4;
        final (dark, light) = size == 0
            ? (_Art.ember, _Art.emberLight)
            : (_Art.stoneDark, _Art.stoneLight);
        canvas.rect(
          pixelSnap(x + cos(a) * far),
          pixelSnap(y + sin(a) * far + beat * beat),
          side,
          side,
          i.isEven ? light : dark,
        );
      }
      if (beat == 1) canvas.disc(x, y, 8, 5, _Art.white);
    case PropKind.drops:
      for (var i = 0; i < 3; i++) {
        final fall = (beat * 5 + i * 7) % 20;
        canvas
          ..rect(x - 2, y + fall - 2, 6, 8, _Art.outline)
          ..rect(x, y + fall, 2, 4, _liquid(size).$2);
      }
    case PropKind.smoke:
      _smoke(canvas, x, y, size, beat);
    case PropKind.circle:
      _circle(canvas, x, y, size, beat);
    case PropKind.again:
      _again(canvas, x, y, size, beat);
    case PropKind.spark:
      canvas
        ..disc(x, y, size + 4, size + 4, _Art.magic)
        ..disc(x, y, size, size, _Art.magicLight)
        ..disc(x, y, size * 0.6, size * 0.6, _Art.white);
    case PropKind.familiar:
      _familiar(canvas, x, y, beat);
    case PropKind.thing || PropKind.thingBehind || PropKind.thingTable:
      canvas.art(Thing.values[size].rows, x, y, cell: beat);
    case PropKind.easel:
      drawEasel(canvas, x, y, size, beat);
    case PropKind.easelBack:
      drawEasel(canvas, x, y, 0, beat, back: true);
    case PropKind.sheet:
      drawSheet(canvas, x, y, size, beat == 1);
    case PropKind.machine:
      drawMachine(canvas, x, y, size);
    case PropKind.knit:
      drawKnit(canvas, x, y, size, beat);
    case PropKind.thread:
      drawThread(canvas, x, y, size, beat);
    case PropKind.tangle:
      drawTangle(canvas, x, y, beat);
    case PropKind.map:
      drawMap(canvas, x, y, size, beat);
    case PropKind.proof:
      drawProof(canvas, x, y, size, beat);
    case PropKind.stamp:
      drawStamp(canvas, x, y);
    case PropKind.bush:
      drawBush(canvas, x, y, beat == 1);
    case PropKind.dial:
      drawDial(canvas, x, y, size, beat);
    case PropKind.spring:
      drawSpring(canvas, x, y, size);
    case PropKind.stand:
      drawStand(canvas, x, y);
    case PropKind.staff:
      drawStaff(canvas, size, beat);
    case PropKind.tracks:
      drawTracks(canvas, y, size, beat == 1);
    case PropKind.lensEye:
      drawLensEye(canvas, x, y, beat == 1);
    case PropKind.tale:
      drawTale(canvas, size);
    case PropKind.pipe:
      drawPipe(canvas, x, y, size, beat == 1);
    case PropKind.finder:
      drawFinder(canvas, size);
    case PropKind.flash:
      canvas.disc(x, y, size, size, _Art.white);
    case PropKind.panel:
      drawPanel(canvas, x, y, size, beat);
    case PropKind.wave:
      drawWave(canvas, y, beat);
    case PropKind.ball:
      drawBall(canvas, x, y, size.abs(), beat, size < 0);
    case PropKind.plant:
      drawPlant(canvas, x, size);
    case PropKind.rain:
      drawRain(canvas, x, y, beat);
    case PropKind.rainbow:
      drawRainbow(canvas, size / 10);
    case PropKind.breath:
      drawBreath(canvas, x, y, size, beat);
    case PropKind.bubbles:
      drawBubbles(canvas, beat);
    case PropKind.spores:
      drawSpores(canvas, beat);
    case PropKind.constellation:
      drawConstellation(canvas, size);
    case PropKind.tree:
      drawTree(canvas, x, size);
    case PropKind.snow:
      drawSnow(canvas, x, y, beat);
    case PropKind.portal:
      drawPortal(canvas, x, y, size, beat);
    case PropKind.block:
      drawBlock(canvas, x, size);
    case PropKind.wire:
      drawWire(canvas, y);
    case PropKind.metronome:
      drawMetronome(canvas, x, size);
    case PropKind.mural:
      drawMural(canvas, size);
    case PropKind.beaker:
      drawBeaker(canvas, x, size, beat);
    case PropKind.campfire:
      drawCampfire(canvas, x, beat);
    case PropKind.barrel:
      drawBarrel(canvas, x);
    case PropKind.robot:
      drawRobot(canvas, x, y, size, beat);
    case PropKind.wheel:
      drawWheel(canvas, x, y, size, beat);
    case PropKind.loupe:
      drawLoupe(canvas, x, y);
    case PropKind.fireflies:
      drawFireflies(canvas, x, y, size, beat);
    case PropKind.pile:
      drawPile(canvas, x, size);
    case PropKind.night:
      _night(canvas, x, y, size, beat);
    case PropKind.eye:
      _eye(canvas, x, y, size, beat);
    case PropKind.glint:
      canvas
        ..rect(x - size, y - 1, size * 2, 2, _Art.white)
        ..rect(x - 1, y - size, 2, size * 2, _Art.white)
        ..rect(x - 3, y - 3, 6, 6, _Art.white);
  }
}

(Color, Color) _heat(int heat) => switch (heat) {
  0 => (_Art.steel, _Art.steelLight),
  1 => (_Art.emberDark, _Art.ember),
  2 => (_Art.ember, _Art.emberLight),
  _ => (_Art.emberLight, _Art.white),
};

(Color, Color) _liquid(int recipe) => recipe == 0
    ? (_Art.potion, _Art.potionLight)
    : (_Art.elixir, _Art.elixirLight);

void _anvil(PixelCanvas canvas, int x, int y) {
  for (final (grow, dark, mid) in [
    (2, _Art.outline, _Art.outline),
    (0, _Art.steelDark, _Art.steel),
  ]) {
    void box(int left, int top, int w, int h, Color c) => canvas.rect(
      x + left - grow,
      y + top - grow,
      w + grow * 2,
      h + grow * 2,
      c,
    );
    box(-26, 20, 52, 12, dark);
    box(-12, 12, 24, 10, dark);
    box(-30, 0, 62, 12, mid);
    // O chifre afina.
    box(-36, 0, 8, 8, mid);
    box(-42, 0, 8, 4, mid);
  }
  canvas
    ..rect(x - 42, y, 74, 2, _Art.steelLight)
    ..rect(x - 30, y + 10, 62, 2, _Art.steelDark);
}

void _heldBlade(PixelCanvas canvas, int x, int y, int size, int heat) {
  final long = 28 + size * 3;
  final (dark, light) = _heat(heat);
  // A tenaz vem de baixo, de fora do quadro.
  canvas
    ..line(x - 3, y, x - 7, 128, 6, _Art.outline)
    ..line(x + 3, y, x + 7, 128, 6, _Art.outline)
    ..line(x - 3, y, x - 7, 128, 2, _Art.steel)
    ..line(x + 3, y, x + 7, 128, 2, _Art.steel)
    ..rect(x - 8, y - long, 16, long + 2, _Art.outline)
    ..rect(x - 6, y - long - 4, 12, 4, _Art.outline)
    ..rect(x - 4, y - long - 8, 8, 4, _Art.outline)
    ..rect(x - 6, y - long, 12, long, dark)
    ..rect(x - 4, y - long - 4, 8, 4, dark)
    ..rect(x - 2, y - long - 6, 4, 2, dark)
    ..rect(x - 4, y - long, 4, long, light);
}

void _stone(PixelCanvas canvas, int x, int y, int cut) {
  final h = 130 - y;
  canvas
    ..rect(x - 26, y - 2, 52, h, _Art.outline)
    ..rect(x - 24, y, 48, h, _Art.stone)
    ..rect(x - 24, y, 48, 4, _Art.stoneLight)
    ..rect(x + 16, y + 4, 8, h, _Art.stoneDark);
  // Cada golpe tira mais do miolo, e a pedra preciosa aparece.
  if (cut > 0) {
    final r = 4.0 + cut * 2;
    canvas.disc(x, y + 16, r + 2, r, _Art.stoneDark);
    for (var i = 0; i < cut; i++) {
      final a = 2.4 * i + 0.6;
      canvas.line(
        x + cos(a) * r,
        y + 16 + sin(a) * r,
        x + cos(a) * (r + 6),
        y + 16 + sin(a) * (r + 6),
        2,
        _Art.stoneDark,
      );
    }
  }
  if (cut < 3) return;
  final g = (cut - 1) * 2;
  for (var i = -g; i <= g; i += 2) {
    final w = g - i.abs();
    canvas.rect(x - w, y + 16 + i, w * 2 + 2, 2, _Art.gem);
  }
  canvas.rect(x - 2, y + 16 - g ~/ 2, 2, max(2, g ~/ 2), _Art.white);
}

void _cauldron(PixelCanvas canvas, int x, int y, int recipe, int beat) {
  final (color, light) = _liquid(recipe);
  canvas
    ..disc(x, y + 17, 35, 21, _Art.outline)
    ..disc(x, y + 17, 33, 19, _Art.steelDark)
    ..disc(x - 22, y + 16, 4, 7, _Art.steel)
    ..disc(x, y, 31, 10, _Art.outline)
    ..disc(x, y, 29, 8, _Art.steel)
    ..disc(x, y, 25, 6, _Art.outline)
    ..disc(x, y + 1, 23, 4, color);
  // Cada bolha sobe na sua vez e estoura.
  for (var i = 0; i < 5; i++) {
    final age = (beat + i * 3) % 8;
    if (age > 5) continue;
    final bx = x + (pixelNoise(i, 21) - 0.5) * 36;
    final by = y - age * 3;
    final r = i.isEven ? 5 : 4;
    canvas
      ..disc(bx, by, r + 1, r + 1, _Art.outline)
      ..disc(bx, by, r - 1, r - 1, i.isEven ? light : color);
  }
}

void _smoke(PixelCanvas canvas, int x, int y, int size, int age) {
  // Cresce em dois passos, sobe e se parte em pedaços cada vez menores.
  final spread = size * (0.5 + age * 0.16);
  final r = size * const [0.55, 0.75, 0.7, 0.5, 0.32, 0.16][age];
  for (final (dy, color, shrink) in [
    (3.0, _Art.smokeDark, 0.0),
    (0.0, _Art.smoke, 2.0),
  ]) {
    for (var i = 0; i < 7; i++) {
      final a = 2 * pi * i / 7 + 0.4;
      final own = r * (0.75 + pixelNoise(i, 31) * 0.5) - shrink;
      canvas.disc(
        x + cos(a) * spread,
        y + sin(a) * spread * 0.6 - age * 4 + dy,
        own,
        own,
        color,
      );
    }
    if (age < 3) {
      canvas.disc(x, y - age * 4 + dy, r - shrink, r - shrink, color);
    }
  }
}

void _circle(PixelCanvas canvas, int x, int y, int r, int beat) {
  void ring(double radius, double dot, double turn, int every, Color color) {
    final n = (2 * pi * radius / 4).ceil();
    for (var i = 0; i < n; i++) {
      if (every > 0 && i % every == 0) continue;
      final a = 2 * pi * i / n + turn;
      canvas.disc(x + cos(a) * radius, y + sin(a) * radius, dot, dot, color);
    }
  }

  final turn = beat * pi / 24;
  ring(r + 0.0, 3, turn, 0, _Art.magic);
  ring(r * 0.8, 2, -turn, 5, _Art.magicLight);
  // As runas andam entre os dois anéis.
  for (var i = 0; i < 8; i++) {
    final a = 2 * pi * i / 8 + turn;
    final cx = pixelSnap(x + cos(a) * r * 0.9);
    final cy = pixelSnap(y + sin(a) * r * 0.9);
    canvas
      ..rect(cx - 4, cy - 4, 8, 8, _Art.magicLight)
      ..rect(cx - 2, cy - 2, 4, 4, i.isEven ? _Art.nightLight : _Art.white);
  }
}

void _again(PixelCanvas canvas, int x, int y, int r, int degrees) {
  const step = pi / 90;
  for (final start in [degrees * pi / 180, degrees * pi / 180 + pi]) {
    for (var i = 0; i < 58; i++) {
      final a = start + i * step;
      canvas.disc(x + cos(a) * r, y + sin(a) * r, 4, 4, canvas.tint);
    }
    // A ponta afina no sentido do giro.
    for (var i = 0; i < 12; i++) {
      final a = start + (58 + i) * step;
      final half = 12 - i;
      canvas.line(
        x + cos(a) * (r - half),
        y + sin(a) * (r - half),
        x + cos(a) * (r + half),
        y + sin(a) * (r + half),
        4,
        canvas.tint,
      );
    }
  }
}

void _familiar(PixelCanvas canvas, int x, int y, int beat) {
  final wag = beat.isEven ? 2 : -2;
  for (final (grow, body, tip) in [
    (2, _Art.outline, _Art.outline),
    (0, _Art.ember, _Art.emberLight),
  ]) {
    canvas
      ..disc(x + wag, y - 18, 4 + grow, 7 + grow, body)
      ..disc(x - 8, y - 11, 4 + grow, 6 + grow, body)
      ..disc(x + 9, y - 10, 4 + grow, 6 + grow, body)
      ..disc(x, y, 15 + grow, 14 + grow, body)
      ..disc(x, y + 4, 10 + (grow == 0 ? 0 : -4), 9, tip);
  }
  final blink = beat % 6 == 5;
  for (final side in const [-6, 4]) {
    canvas.rect(x + side, y + (blink ? 2 : -2), 4, blink ? 2 : 6, _Art.outline);
  }
  canvas.rect(x - 2, y + 6, 4, 2, _Art.outline);
}

void _night(PixelCanvas canvas, int x, int y, int r, int beat) {
  // A beira em xadrez: o céu se desfaz no fundo do card.
  bool odd(int px, int py) => ((px + py) ~/ pixelDot).isEven;
  canvas
    ..disc(x, y, r, r, _Art.nightLight, keep: odd)
    ..disc(x, y, r * 0.95, r * 0.95, _Art.nightLight)
    ..disc(x, y, r * 0.88, r * 0.88, _Art.night);
  bool inside(num px, num py) =>
      pow(px - x, 2) + pow(py - y, 2) < pow(r * 0.9, 2);
  // Pelas beiradas: no meio está ele.
  for (var i = 0; i < 12; i++) {
    final a = 2 * pi * i / 12 + 0.3;
    final far = 43 + 11 * pixelNoise(i, 51);
    final sx = pixelSnap(64 + cos(a) * far), sy = pixelSnap(64 + sin(a) * far);
    if (!inside(sx, sy)) continue;
    final big = (beat + i) % 4 == 0;
    canvas.rect(sx - 2, sy - 2, 4, 4, _Art.magicLight);
    if (big) {
      canvas
        ..rect(sx - 6, sy - 1, 12, 2, _Art.white)
        ..rect(sx - 1, sy - 6, 2, 12, _Art.white);
    }
  }
  // Uma cadente cruza por trás.
  final sx = 128 - beat * 14, sy = 4 + beat * 5;
  if (beat < 10 && inside(sx, sy)) {
    canvas
      ..line(sx, sy, sx + 20, sy - 8, 2, _Art.magicLight)
      ..rect(sx - 2, sy - 2, 4, 4, _Art.white);
  }
}

void _eye(PixelCanvas canvas, int x, int y, int open, int look) {
  if (open == 0) {
    canvas
      ..rect(x - 12, y - 2, 24, 4, _Art.nightLight)
      ..rect(x - 8, y, 16, 2, _Art.magicLight);
    return;
  }
  final h = open * 3.0;
  canvas
    ..disc(x, y, 18, h + 3, _Art.nightLight)
    ..disc(x, y, 15, h, _Art.white)
    ..disc(x + look, y, min(6, h), min(7, h), _Art.magic)
    ..disc(x + look, y, min(3, h), min(4, h), _Art.outline);
}
