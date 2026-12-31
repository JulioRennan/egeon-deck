import 'dart:math';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_stage.dart';

typedef _Art = EgeonDuoArt;

/// Os sinais de um caractere que aparecem nas cenas.
enum DuoSign {
  ask(['.###.', '#...#', '....#', '..##.', '..#..', '.....', '..#..']),
  alert(['##', '##', '##', '##', '..', '##']),
  yes(['......#', '.....##', '#...##.', '##.##..', '.###...', '..#....']),
  no(['#...#', '##.##', '.###.', '##.##', '#...#']),
  sleep(['####', '..#.', '.#..', '####']),
  note(['..##', '..#.', '..#.', '###.', '###.']),
  heart(['.#.#.', '#####', '#####', '.###.', '..#..']),
  one(['.#.', '##.', '.#.', '.#.', '###']),
  two(['##.', '..#', '.#.', '#..', '###']),
  three(['##.', '..#', '.#.', '..#', '##.']),
  four(['#.#', '#.#', '###', '..#', '..#']);

  const DuoSign(this.rows);

  final List<String> rows;
}

/// Os objetos de cena. Cada um se desenha de pé na origem: centrado em x, com
/// a base em y 0, para entrar com `put`.
extension DuoProps on DuoStage {
  void sign(DuoSign sign, int color, {num x = 0, num y = 0, int cell = 1}) {
    final left = (x - sign.rows.first.length * cell / 2).round();
    final top = (y - sign.rows.length * cell / 2).round();
    for (final (j, row) in sign.rows.indexed) {
      for (var i = 0; i < row.length; i++) {
        if (row[i] != '#') continue;
        rect(left + i * cell, top + j * cell, cell, cell, color);
      }
    }
  }

  /// Um sinal solto no ar, com contorno.
  void float(
    DuoSign glyph,
    int color,
    num x,
    num y, {
    int cell = 1,
    double alpha = 1,
    double turn = 0,
  }) => put(
    () => sign(glyph, color, cell: cell),
    x: x,
    y: y,
    alpha: alpha,
    turn: turn,
  );

  /// O brilho de quatro pontas; [age] de 0 a 1.
  void twinkle(num x, num y, double age, {int color = _Art.goldLight}) {
    if (age <= 0 || age >= 1) return;
    final reach = (sin(age * pi) * 3.2).round();
    for (var i = -reach; i <= reach; i++) {
      dot(x + i, y, i == 0 ? _Art.white : color, 1 - i.abs() / (reach + 1.5));
      dot(x, y + i, i == 0 ? _Art.white : color, 1 - i.abs() / (reach + 1.5));
    }
  }

  void steam(num x, num y, int beat, {double alpha = .6, int rise = 13}) {
    for (var i = 0; i < rise; i++) {
      final wave = sin((i + beat * .8) / 2.4) * 1.6;
      final fade = alpha * (1 - i / rise);
      dot(x + wave, y - i, _Art.white, fade);
      dot(x + wave + 1, y - i, _Art.white, fade * .6);
    }
  }

  /// Uma baforada que se abre e some; [age] de 0 a 1.
  void puff(num x, num y, double age, {int color = _Art.smoke, num size = 7}) {
    if (age <= 0 || age >= 1) return;
    final r = size * (.45 + age * .75);
    // Num grupo só: cada bolinha com a sua transparência marcaria as emendas.
    put(
      () {
        // Tamanhos e distâncias soltos: em roda certinha viraria cata-vento.
        final count = size > 9 ? 11 : 6;
        for (var i = 0; i < count; i++) {
          final a = i * 2.4 + .4;
          final far = r * age * (.45 + duoNoise(i, 7) * .75);
          final round = r * (.4 + duoNoise(i, 8) * .3) * (1 - age * .5);
          final high = -sin(a) * .5 + .5;
          disc(
            cos(a) * far,
            sin(a) * far * .75,
            round,
            round * .92,
            duoMix(duoMix(color, _Art.ink, .16), color, high),
          );
        }
      },
      x: x,
      y: y - age * 4,
      alpha: (1 - age) * .85,
      outline: false,
    );
  }

  /// Uma onda de som do lado direito de ([x], [y]).
  void arc(num x, num y, num r, int color, double alpha) {
    for (var a = -.75; a <= .75; a += .8 / r) {
      for (final wide in const [0, 1]) {
        dot(x + cos(a) * (r + wide), y + sin(a) * (r + wide), color, alpha);
      }
    }
  }

  /// Riscos de batida em volta de um ponto.
  void knock(num x, num y, int beat, {int color = _Art.white, num r = 7}) {
    for (var i = 0; i < 6; i++) {
      final a = i * pi / 3 + .5;
      final from = r + beat, to = r + beat + 3;
      line(
        x + cos(a) * from,
        y + sin(a) * from,
        x + cos(a) * to,
        y + sin(a) * to,
        color,
        alpha: max(0, 1 - beat * .22),
      );
    }
  }

  // ---- bola de cristal

  void ballStand() {
    rect(-9, -3, 18, 3, _Art.gold);
    rect(-9, -3, 18, 1, _Art.goldLight);
    rect(-6, -6, 12, 3, _Art.goldDark);
    rect(-6, -6, 12, 1, _Art.gold);
  }

  /// O vidro e a névoa, com o centro na origem. [mist] de 0 a 1.
  void ballGlass(num r, int tint, int beat, double mist) {
    disc(0, 0, r, r, duoMix(_Art.night, tint, .28));
    disc(0, 1, r - 2, r - 2, duoMix(_Art.night, tint, .42));
    for (var i = 0; i < 9 && mist > 0; i++) {
      final a = i * .7 + beat * .09 * (i.isEven ? 1 : -1);
      final d = r * (.2 + .55 * duoNoise(i, 7));
      disc(
        cos(a) * d,
        sin(a) * d * .8,
        3.4,
        2.3,
        i % 3 == 0 ? _Art.white : tint,
        alpha: mist * .5,
        keep: (x, y) => x * x + y * y < (r - 1) * (r - 1),
      );
    }
  }

  void ballShine(num r) {
    for (var i = 0; i < 7; i++) {
      final a = pi + .25 + i * .15;
      dot(cos(a) * (r - 2), sin(a) * (r - 2), _Art.white, .75);
      if (i > 1 && i < 5) {
        dot(cos(a) * (r - 3), sin(a) * (r - 3), _Art.white, .4);
      }
    }
    ring(0, 0, r, 1, _Art.glass, alpha: .35);
  }

  /// O povo pequeno da bancada: 0 ferreiro, 1 escriba, 2 cozinheiro.
  void helper(int who, {bool arm = false, bool scared = false}) {
    const hats = [_Art.red, _Art.blue, _Art.white];
    const coats = [_Art.woodDark, _Art.purple, _Art.green];
    rect(-3, -5, 6, 5, coats[who]);
    rect(-3, -10, 6, 5, _Art.skin);
    rect(-3, -11, 6, 2, hats[who]);
    if (who == 0) rect(-1, -13, 3, 2, hats[who]);
    if (who == 1) rect(-4, -10, 8, 1, hats[who]);
    if (who == 2) rect(-3, -14, 6, 3, hats[who]);
    dot(-2, -8, _Art.eye);
    dot(1, -8, _Art.eye);
    if (scared) rect(-1, -6, 2, 1, _Art.redDark);
    rect(3, arm ? -7 : -4, 2, 2, _Art.skin);
  }

  void cloth(double spread) {
    final w = 15.0 * spread;
    poly([
      (-w, 0), (-w * .8, -20), (-4, -29), (4, -29), (w * .8, -20), (w, 0), //
    ], _Art.purple);
    for (var i = -2; i <= 2; i++) {
      line(i * 2, -27, i * w * .42, -1, _Art.purpleDark);
      line(i * 2 - 1, -26, i * w * .42 - 2, -3, _Art.purpleLight, alpha: .4);
    }
    rect(-w, -2, w * 2, 2, _Art.gold);
  }

  // ---- chá

  /// A xícara; [fill] de 0 a 1.
  void cup(double fill, {int brew = _Art.brew}) {
    ring(8, -6, 3.4, 1.4, _Art.white);
    poly([(-7, -11), (7, -11), (5, -1), (-5, -1)], _Art.white);
    rect(-5, -1, 10, 1, _Art.smoke);
    poly([(3, -10), (7, -10), (5, -1), (2, -1)], _Art.smoke);
    rect(-7, -7, 14, 2, _Art.blue, .75);
    disc(0, -11, 7, 1.8, _Art.smokeDark);
    if (fill > 0) disc(0, -11 + (1 - fill), 6, 1.3, brew);
  }

  void saucer() {
    disc(0, -1, 11, 1.6, _Art.white);
    disc(0, 0, 9, 1, _Art.smoke);
  }

  void teapot() {
    ring(-11, -8, 4.6, 1.8, _Art.blueDark);
    line(9, -5, 15, -12, _Art.blue, width: 3);
    disc(0, -7, 10, 7.4, _Art.blue);
    disc(-3, -10, 4, 2.4, _Art.blueLight);
    rect(-7, -1, 14, 1, _Art.blueDark);
    disc(0, -14, 5, 1.4, _Art.blueDark);
    disc(0, -16, 1.6, 1.4, _Art.gold);
    for (var i = -2; i <= 2; i++) {
      dot(i * 3, -4 + i.abs() % 2, _Art.white);
    }
  }

  void cookie({bool half = false}) {
    disc(0, 0, 5, 5, _Art.cookie, keep: half ? (_, y) => y < 1 : null);
    disc(-1, -1, 3, 3, _Art.cookieLight, keep: half ? (_, y) => y < 1 : null);
    for (final (x, y) in const [(-2, -3), (2, -2), (0, 0), (-3, 1), (2, 3)]) {
      if (half && y > 0) continue;
      rect(x, y, 2, 2, _Art.woodDeep);
    }
  }

  void plate() {
    disc(0, -1, 10, 1.8, _Art.redLight);
    disc(0, -2, 8, 1, _Art.white);
  }

  // ---- pescaria

  void sea(num top, int beat, {double alpha = 1}) {
    for (var x = 0; x < DuoStage.size; x++) {
      final y = top + sin((x + beat * 1.3) / 6) * 1.4;
      for (var j = y.round(); j < DuoStage.size; j++) {
        final deep = (j - y) / 20;
        dot(
          x,
          j,
          j - y < 1.2
              ? _Art.glass
              : duoMix(_Art.blue, _Art.blueDark, deep.clamp(0, 1).toDouble()),
          alpha,
        );
      }
    }
    for (var i = 0; i < 6; i++) {
      final x = (duoNoise(i, 1) * 92 + beat * (.4 + .1 * i)) % 96 - 2;
      rect(x, top + 5 + i * 2, 5, 1, _Art.blueLight, .5 * alpha);
    }
  }

  /// O casco, com a origem no meio da borda de cima.
  void boat() {
    poly([(-37, 0), (37, 0), (29, 14), (-29, 14)], _Art.wood);
    poly([(-36, 5), (36, 5), (33, 9), (-33, 9)], _Art.woodLight);
    line(-33, 9, 33, 9, _Art.woodDark);
    rect(-39, -3, 78, 4, _Art.woodLight);
    rect(-39, -3, 78, 1, _Art.plank);
    rect(-39, 1, 78, 1, _Art.woodDark);
    for (final x in const [-24, 0, 24]) {
      dot(x, 3, _Art.woodDeep);
      dot(x, 7, _Art.woodDeep);
    }
  }

  void bobber() {
    disc(0, 0, 2.4, 2.6, _Art.white);
    disc(0, -1, 2.4, 1.8, _Art.red);
    rect(0, -5, 1, 2, _Art.ink);
  }

  void boot() => art(const [
    '..ddddd...', '..dbbbd...', '..dbbbd...', '..dbbbd...', '..dbbbdd..', //
    '.ddbbbbddd', '.dbbbbbbbd', '.dBbbbbbbd', '.DDDDDDDDD', '.DDD..DDDD',
  ], y: 5);

  void fish(int beat) {
    final flick = beat % 4 < 2 ? 1 : -1;
    poly([(-7, 0), (-14, -5 + flick), (-14, 5 + flick)], _Art.goldDark);
    disc(1, 0, 9, 5.4, _Art.gold);
    disc(1, -2, 7, 2.6, _Art.goldLight);
    poly([(-2, -5), (4, -9), (5, -4)], _Art.goldDark);
    for (final (x, y) in const [(-3, 0), (0, 2), (0, -2), (-4, 3)]) {
      dot(x, y, _Art.goldDark);
    }
    disc(6, -1, 1.6, 1.6, _Art.white);
    dot(6, -1, _Art.eye);
    dot(9, 1, _Art.goldDark);
  }

  void butterfly(int beat) {
    final open = beat % 4 < 2;
    final w = open ? 4.0 : 1.8;
    for (final s in const [-1, 1]) {
      disc(s * w * .8, -1, w, 2.6, _Art.purpleLight);
      disc(s * w * .7, 2, w * .7, 1.8, _Art.pink);
    }
    rect(0, -3, 1, 7, _Art.ink);
  }

  // ---- cartas

  void card(num x0, num y0, num x1, num y1, {int color = _Art.red}) {
    line(x0, y0, x1, y1, _Art.white, width: 3);
    line(x0, y0, x1, y1, color);
  }

  void cardFace(DuoSign sign, int color) {
    rect(-5, -7, 10, 14, _Art.white);
    this.sign(sign, color);
  }

  // ---- mural

  void board() {
    rect(-20, -17, 40, 34, _Art.woodDark);
    rect(-20, -17, 40, 1, _Art.woodLight);
    rect(-18, -15, 36, 30, _Art.cork);
    for (var i = 0; i < 44; i++) {
      final x = -18 + (duoNoise(i, 21) * 35).floor();
      final y = -15 + (duoNoise(i, 22) * 29).floor();
      dot(x, y, i.isEven ? _Art.corkDark : _Art.corkLight);
    }
  }

  void stickyNote(int color, {bool done = false}) {
    rect(-4, -4, 9, 9, color);
    rect(-4, -4, 9, 2, duoMix(color, _Art.bright, .35));
    final ink = duoMix(color, _Art.ink, .6);
    if (done) {
      sign(DuoSign.yes, ink, y: 1);
    } else {
      rect(-2, 0, 5, 1, ink);
      rect(-2, 2, 4, 1, ink);
    }
  }

  void pin(num x, num y, int color) {
    disc(x, y, 1.4, 1.4, color);
    dot(x - 1, y - 1, _Art.white);
  }

  // ---- mapa

  void parchment(double open) {
    final w = 34 * open;
    if (w > 1) {
      rect(-w, -13, w * 2, 26, _Art.paper);
      rect(-w, 10, w * 2, 3, _Art.paperDark);
      rect(-w, -13, w * 2, 1, _Art.white);
    }
    for (final s in const [-1, 1]) {
      rect(s * w - 2, -15, 5, 30, _Art.paperDark);
      rect(s * w - 1, -15, 1, 30, _Art.white);
      rect(s * w + 2, -15, 1, 30, _Art.paperDeep);
    }
  }

  void mapInk() {
    disc(17, -6, 13, 5, _Art.blueLight, alpha: .9);
    for (final (x, y) in const [(10, -7), (17, -4), (22, -8)]) {
      path([(x, y), (x + 1, y - 1), (x + 2, y), (x + 3, y - 1)], _Art.blue);
    }
    for (final x in const [-26, -21]) {
      poly([(x - 4, -3), (x, -11), (x + 4, -3)], _Art.paperDeep);
      poly([(x - 1, -8), (x, -11), (x + 2, -8)], _Art.white);
    }
    for (final (x, y) in const [(-10, -8), (-6, -7), (-12, 7), (28, 6)]) {
      disc(x, y - 2, 2.4, 2.4, _Art.green);
      rect(x, y, 1, 2, _Art.woodDark);
    }
  }

  void pawn(int color) {
    disc(0, -9, 2.6, 2.6, color);
    poly([(-2, -7), (2, -7), (4, 0), (-4, 0)], color);
    disc(-1, -10, 1, 1, duoMix(color, _Art.bright, .5));
    rect(-4, -1, 8, 1, duoMix(color, _Art.ink, .35));
  }

  void flag(int color, int beat) {
    rect(0, -15, 1, 15, _Art.woodDeep);
    final wave = beat % 6 < 3 ? 0 : 1;
    rect(1, -15 + wave, 8, 5, color);
    rect(1, -15 + wave, 8, 1, duoMix(color, _Art.bright, .4));
    dot(8, -13 + wave, duoMix(color, _Art.ink, .3));
  }

  // ---- blocos

  void block(int number) {
    const colors = [_Art.red, _Art.gold, _Art.green, _Art.blue];
    const signs = [DuoSign.one, DuoSign.two, DuoSign.three, DuoSign.four];
    final color = colors[number - 1];
    rect(-7, -11, 14, 11, color);
    rect(-7, -11, 14, 2, duoMix(color, _Art.bright, .4));
    rect(5, -11, 2, 11, duoMix(color, _Art.ink, .25));
    rect(-7, -2, 14, 2, duoMix(color, _Art.ink, .25));
    sign(signs[number - 1], _Art.white, x: 0, y: -5);
  }

  void bulb(bool lit) {
    disc(0, -8, 4.6, 4.6, lit ? _Art.goldLight : _Art.smoke);
    disc(-1, -9, 2, 2, _Art.white);
    rect(-2, -4, 4, 3, _Art.steel);
    rect(-2, -3, 4, 1, _Art.steelDark);
  }

  // ---- conferência

  /// A folha com as linhas; [done] quantas já passaram, [bug] a linha torta.
  void sheet(double long, int done, {bool wrong = false}) {
    final h = 36 * long;
    rect(-15, -20, 30, h, _Art.paper);
    rect(12, -20, 3, h, _Art.paperDark);
    for (var i = 0; i < 4; i++) {
      final y = -13 + i * 7;
      if (y + 3 > -20 + h) break;
      final bad = wrong && i == 2;
      rect(-7, y, 16, 1, bad ? _Art.red : _Art.steelDark);
      rect(-7, y + 2, bad ? 6 : 11, 1, bad ? _Art.red : _Art.steel);
      if (i < done) sign(DuoSign.yes, _Art.green, x: -11, y: y + 1);
    }
    rect(-17, -23, 34, 5, _Art.paperDark);
    rect(-17, -23, 34, 1, _Art.white);
    rect(-17, -19, 34, 1, _Art.paperDeep);
    rect(-17, -20 + h, 34, 3, _Art.paperDark);
  }

  /// A lupa, com o meio da lente na origem.
  void loupe(void Function()? inside, {num r = 8}) {
    line(r * .7, r * .7, r * .7 + 8, r * .7 + 8, _Art.woodDark, width: 3);
    disc(0, 0, r, r, duoMix(_Art.glass, _Art.bright, .45));
    inside?.call();
    ring(0, 0, r + 1, 2, _Art.gold);
    for (var i = 0; i < 4; i++) {
      final a = pi + .5 + i * .25;
      dot(cos(a) * (r - 2), sin(a) * (r - 2), _Art.white, .8);
    }
  }

  /// O besouro da entrega.
  void bug(int beat, {bool big = false}) {
    final s = big ? 1.6 : 1.0;
    final leg = beat % 4 < 2 ? 1 : -1;
    for (final side in const [-1, 1]) {
      for (var i = -1; i <= 1; i++) {
        final kick = (i.isEven ? leg : -leg) * side;
        line(
          side * 2 * s,
          i * 2 * s,
          side * 5 * s,
          i * 2.6 * s + kick,
          _Art.ink,
        );
      }
      line(side, -3 * s, side * 3 * s, -6 * s, _Art.ink);
    }
    disc(0, 0, 3.4 * s, 4 * s, _Art.red);
    disc(-1, -1, 1.6 * s, 2 * s, _Art.redLight);
    line(0, -3 * s, 0, 4 * s, _Art.redDark);
    disc(0, -3.4 * s, 2 * s, 1.5 * s, _Art.ink);
    dot(-1 * s, 1 * s, _Art.ink);
    dot(2 * s, 0, _Art.ink);
  }

  void jar() {
    rect(-7, -14, 14, 14, _Art.glass, .45);
    rect(-7, -14, 1, 14, _Art.white, .8);
    rect(-5, -12, 1, 8, _Art.white, .8);
    rect(6, -14, 1, 14, _Art.steelLight, .8);
    rect(-6, -17, 12, 3, _Art.woodLight);
    rect(-6, -15, 12, 1, _Art.woodDark);
  }

  void stamp() {
    disc(0, -11, 3, 3, _Art.woodLight);
    rect(-1, -9, 3, 5, _Art.wood);
    rect(-5, -4, 10, 3, _Art.woodDark);
    rect(-5, -1, 10, 1, _Art.green);
  }

  void seal({num x = 0, num y = 0, int color = _Art.green}) {
    ring(x, y, 5.4, 1, color);
    sign(color == _Art.green ? DuoSign.yes : DuoSign.no, color, x: x, y: y);
  }

  void quill() {
    line(0, 0, 6, -9, _Art.paperDeep);
    poly([(3, -5), (6, -14), (11, -18), (10, -10)], _Art.white);
    line(4, -6, 10, -16, _Art.smokeDark);
  }

  // ---- esteira

  void belt(int beat, {bool running = true}) {
    rect(-46, -6, 92, 5, _Art.steelDark);
    rect(-46, -6, 92, 1, _Art.steel);
    final slide = running ? beat : 0;
    for (var x = -48; x < 48; x += 8) {
      rect(x + slide % 8, -5, 3, 3, _Art.ink, .5);
    }
    for (var x = -38; x < 46; x += 19) {
      disc(x, 0, 2.6, 2.6, _Art.steelLight);
      dot(x, 0, _Art.ink);
    }
  }

  /// A encomenda na esteira: 0 e 1 inteiras, 2 rachada, 3 consertada.
  void parcel(int kind, {bool stamped = false}) {
    final color = [_Art.blue, _Art.purple, _Art.red, _Art.red][kind];
    rect(-10, -17, 20, 17, color);
    rect(-10, -17, 20, 3, duoMix(color, _Art.bright, .35));
    rect(7, -17, 3, 17, duoMix(color, _Art.ink, .25));
    if (kind != 2) rect(-2, -17, 4, 17, _Art.goldLight, .9);
    if (kind == 2) {
      path(
        const [
          (-4, -17), (-1, -13), (-5, -10), (0, -6), (-3, 0), //
        ],
        _Art.ink,
        width: 1.6,
      );
      path(const [(4, -14), (7, -11), (5, -8)], _Art.ink);
    }
    if (kind == 3) {
      disc(-4, -18, 3, 2, _Art.goldLight);
      disc(4, -18, 3, 2, _Art.goldLight);
    }
    if (stamped) {
      disc(0, -8, 6.4, 6.4, _Art.white);
      seal(y: -8);
    }
  }

  // ---- frascos

  void flask(int brew, double level, int beat, {bool boil = false}) {
    poly(
      [(-3, -18), (3, -18), (3, -12), (8, -1), (-8, -1), (-3, -12)], //
      _Art.glass,
      alpha: .55,
    );
    final top = -1 - 9 * level;
    for (var y = top.round(); y < -1; y++) {
      final half = min(7, 3 + (y + 12) * .5);
      rect(
        -half,
        y,
        half * 2,
        1,
        y == top.round() ? duoMix(brew, _Art.bright, .4) : brew,
      );
    }
    for (var i = 0; i < (boil ? 7 : 3); i++) {
      final up = (beat * (boil ? 1.4 : .5) + i * 3.1) % (9 * level + 1);
      dot(-4 + i * 1.4, -2 - up, _Art.white, .8);
    }
    rect(-4, -19, 8, 2, _Art.white, .9);
    line(-3, -11, -6, -4, _Art.white, alpha: .8);
    rect(-8, -1, 16, 1, _Art.steelLight);
  }

  void dropper(int brew) {
    disc(0, -14, 2.4, 3, _Art.redDark);
    rect(-1, -11, 3, 8, _Art.glass, .8);
    rect(-1, -7, 3, 4, brew);
    rect(0, -3, 1, 3, _Art.steelLight);
  }

  // ---- pergunta

  void paddle(int side) {
    rect(-1, 0, 3, 20, _Art.woodDark);
    rect(-14, -21, 28, 21, _Art.woodLight);
    rect(-12, -19, 24, 17, _Art.paper);
    if (side == 0) {
      sign(DuoSign.ask, _Art.red, y: -10, cell: 2);
    } else {
      rect(-12, -19, 12, 17, _Art.mint);
      rect(0, -19, 12, 17, _Art.rose);
      sign(DuoSign.yes, _Art.greenDark, x: -6, y: -10);
      sign(DuoSign.no, _Art.redDark, x: 6.6, y: -10);
    }
  }

  void orb(int color, int beat) {
    disc(0, -6, 6.4, 6.4, color);
    disc(0, -4, 5, 4, duoMix(color, _Art.ink, .18));
    disc(-2, -8, 2.4, 2, duoMix(color, _Art.bright, .65));
    final a = beat * .2;
    dot(cos(a) * 3, -6 + sin(a) * 3, _Art.white);
    dot(cos(a + 2.4) * 4, -6 + sin(a + 2.4) * 3, _Art.white, .7);
  }

  // ---- entrega

  /// O baú; [open] de 0 a 1.
  void chest(double open) {
    final lid = (10 * open).round();
    if (open > 0) {
      rect(-16, -16 - lid, 32, 5 + lid, _Art.woodDeep);
      rect(-14, -14 - lid, 28, 3 + lid, _Art.goldDark, .6);
    }
    rect(-17, -22 - lid, 34, 9 - (4 * open).round(), _Art.wood);
    rect(-17, -22 - lid, 34, 2, _Art.woodLight);
    rect(-16, -13, 32, 13, _Art.wood);
    rect(-16, -13, 32, 2, open > 0 ? _Art.goldLight : _Art.woodDark);
    for (final x in const [-14, 11]) {
      rect(x, -22 - lid, 3, 9 - (4 * open).round(), _Art.gold);
      rect(x, -13, 3, 13, _Art.gold);
      dot(x, -10, _Art.goldLight);
      dot(x, -3, _Art.goldDark);
    }
    rect(-16, -5, 32, 1, _Art.woodDark);
    if (open == 0) {
      rect(-3, -15, 6, 7, _Art.gold);
      rect(-1, -13, 2, 3, _Art.ink);
    }
  }

  void key() => art(const [
    '.yyy......', 'yY.yy.....', 'y...yyyyyy', 'yy.yy..y.y', '.yyy...y.y', //
  ], y: 2);

  void gem() {
    poly([(-8, -9), (-4, -14), (4, -14), (8, -9), (0, 0)], _Art.blueLight);
    poly([(-4, -14), (4, -14), (3, -9), (-3, -9)], _Art.white);
    poly([(-3, -9), (3, -9), (0, 0)], _Art.glass);
    poly([(3, -9), (8, -9), (0, 0)], _Art.blue);
  }

  /// A luz que sai de trás dele, em leque.
  void rays(num x, num y, int beat, double strong) {
    for (var i = 0; i < 9; i++) {
      final a = -pi + (i + .5) * pi / 9 + sin(beat * .06) * .09;
      final long = (i.isEven ? 62 : 48) * strong;
      poly(
        [
          (x, y),
          (x + cos(a - .1) * long, y + sin(a - .1) * long),
          (x + cos(a + .1) * long, y + sin(a + .1) * long),
        ],
        _Art.goldLight,
        alpha: .36 * strong,
      );
    }
  }

  void rocket({bool lit = false, int beat = 0}) {
    if (lit) {
      final long = 6 + beat % 3 * 2;
      poly([(-2, 0), (2, 0), (0, long)], _Art.emberLight);
      poly([(-1, 0), (1, 0), (0, long - 3)], _Art.white);
    }
    rect(1, -2, 1, 12, _Art.woodLight);
    rect(-3, -13, 6, 13, _Art.red);
    rect(-3, -13, 2, 13, _Art.redLight);
    rect(-3, -9, 6, 2, _Art.white);
    rect(-3, -5, 6, 2, _Art.white);
    poly([(-4, -13), (4, -13), (0, -20)], _Art.blue);
  }

  /// Um fogo que se abre; [age] de 0 a 1.
  void burst(num x, num y, double age, int color, {num size = 16}) {
    if (age <= 0 || age >= 1) return;
    final r = size * (1 - pow(1 - age, 2.4));
    final fall = age * age * 9;
    for (var i = 0; i < 18; i++) {
      final a = i * pi / 9 + .1;
      final reach = r * (i.isEven ? 1 : .68);
      for (var k = 0; k < 5; k++) {
        final d = reach * (1 - k * .13);
        final px = x + cos(a) * d, py = y + sin(a) * d + fall * (1 - k * .15);
        final fade = (1 - age * .8) * (1 - k * .17);
        dot(px, py, k == 0 ? _Art.white : color, fade);
        if (k == 0) dot(px + 1, py, color, fade);
      }
    }
    if (age < .25) disc(x, y, 5, 5, _Art.white, alpha: 1 - age * 4);
  }

  void cake({bool cut = false}) {
    disc(0, -1, 17, 2, _Art.smoke);
    rect(-13, -12, 26, 11, _Art.cake);
    rect(-13, -7, 26, 2, _Art.red);
    rect(-13, -14, 26, 4, _Art.pinkLight);
    for (var i = 0; i < 6; i++) {
      rect(-13 + i * 4.6, -10, 3, 2 + i * 7 % 3, _Art.pinkLight);
    }
    for (final x in const [-9, -4, 5, 10]) {
      disc(x, -15, 1.6, 1.4, _Art.red);
    }
    if (cut) {
      poly([(3, -16), (14, -16), (14, -1), (6, -1)], _Art.cakeLight);
      rect(6, -7, 7, 2, _Art.red);
    }
  }

  void candle(int flame) {
    rect(-1, -9, 3, 9, _Art.blueLight);
    dot(0, -7, _Art.white);
    dot(1, -4, _Art.white);
    rect(0, -11, 1, 2, _Art.ink);
    if (flame > 0) {
      final sway = flame % 6 < 3 ? 0 : 1;
      disc(sway * .5, -14, 1.8, 3, _Art.ember);
      disc(sway * .5, -13, 1, 1.8, _Art.goldLight);
    }
  }

  void match(int flame) {
    line(0, 0, 7, 7, _Art.woodLight, width: 1.6);
    disc(0, 0, 1.4, 1.4, _Art.red);
    if (flame > 0) {
      final sway = flame % 4 < 2 ? 0 : 1;
      disc(sway - 1, -3, 1.8, 3, _Art.ember);
      disc(sway - 1, -2, 1, 1.6, _Art.goldLight);
    }
  }

  void confetti(int beat, {int count = 26, int start = 0}) {
    const colors = [
      _Art.red, _Art.gold, _Art.greenLight, _Art.blueLight, _Art.pink, //
      _Art.purpleLight,
    ];
    for (var i = 0; i < count; i++) {
      final fall = 1.1 + duoNoise(i, 5) * 1.1;
      final y = -6 - duoNoise(i, 6) * 40 + (beat - start) * fall;
      if (y < -3 || y > 92) continue;
      final x = duoNoise(i, 8) * 88 + 2 + sin(beat * .25 + i) * 2.4;
      final flat = (beat + i) % 6 < 3;
      rect(x, y, flat ? 3 : 2, flat ? 1 : 2, colors[i % 6]);
    }
  }

  // ---- folga

  void nightcap(int beat) {
    final sway = sin(beat * .16) * 1.4;
    poly(
      [(-13, 0), (13, 0), (9, -11), (17 + sway, -4), (13, -15), (0, -17)], //
      _Art.blue,
    );
    line(-6, -4, -1, -14, _Art.blueLight, width: 2);
    line(5, -3, 7, -13, _Art.blueLight, width: 2);
    rect(-14, -2, 28, 4, _Art.white);
    rect(-14, 1, 28, 1, _Art.smoke);
    disc(18 + sway, -3, 2.6, 2.6, _Art.white);
  }

  void pillow() {
    disc(0, -5, 23, 6, _Art.white);
    disc(0, -3, 22, 3.4, _Art.smoke);
    disc(-3, -7, 14, 2.4, _Art.bright);
    for (final s in const [-1, 1]) {
      disc(s * 23, -5, 2, 2, _Art.blueLight);
    }
  }

  void bubble(num r, {double alpha = 1, int beat = 0}) {
    if (r < 1) return;
    disc(0, 0, r, r, _Art.glass, alpha: .22 * alpha);
    ring(0, 0, r, 1, _Art.glass, alpha: .85 * alpha);
    if (r > 3) {
      for (var i = 0; i < 5; i++) {
        final a = pi + .35 + i * .22;
        dot(cos(a) * (r - 2), sin(a) * (r - 2), _Art.white, alpha);
      }
      final b = beat * .05;
      dot(cos(b) * (r - 2), sin(b) * (r - 2), _Art.pink, alpha);
      dot(cos(b + .3) * (r - 2), sin(b + .3) * (r - 2), _Art.gold, alpha);
    } else {
      dot(-1, -1, _Art.white, alpha);
    }
  }

  void wand() {
    line(0, 5, 0, 14, _Art.pink, width: 1.8);
    ring(0, 0, 4.4, 1.4, _Art.pink);
    disc(0, 0, 2.8, 2.8, _Art.glass, alpha: .4);
  }

  void soapPot() {
    rect(-6, -10, 12, 10, _Art.green);
    rect(-6, -10, 3, 10, _Art.greenLight);
    rect(-7, -12, 14, 3, _Art.greenDark);
    disc(0, -12, 5, 1.2, _Art.glass);
  }

  void mug() {
    ring(7, -5, 3, 1.3, _Art.red);
    rect(-5, -10, 10, 10, _Art.red);
    rect(-5, -10, 2, 10, _Art.redLight);
    rect(-5, -10, 10, 1, _Art.white);
    sign(DuoSign.heart, _Art.white, y: -5);
  }

  /// O gato: 0 sentado, 1 e 2 andando, 3 deitado; [paw] estica a pata.
  void cat(int pose, int beat, {num paw = 0, bool shut = false, int look = 0}) {
    const fur = _Art.fur, light = _Art.furLight;
    final tail = sin(beat * .3) * 2;
    if (pose == 3) {
      line(12, -3, 17, -7 + tail, fur, width: 3);
      disc(2, -4, 12, 4.6, fur);
      disc(2, -6, 9, 2, light);
    } else if (pose == 0) {
      path([(6, -2), (11, -4), (12, -9 + tail)], fur, width: 3);
      disc(1, -5, 6.4, 6, fur);
      disc(0, -4, 3, 4, light);
      rect(-4, -2, 3, 2, _Art.white);
      rect(0, -2, 3, 2, _Art.white);
    } else {
      line(9, -7, 14, -13 + tail, fur, width: 3);
      disc(1, -7, 9.6, 4.2, fur);
      disc(1, -9, 7, 1.6, light);
      final step = pose == 1 ? 1 : -1;
      for (final (x, s) in const [(-6, 1), (-3, -1), (5, -1), (8, 1)]) {
        line(x, -4, x + s * step, -1, fur, width: 2);
      }
    }
    final hx = pose == 3
        ? -9
        : pose == 0
        ? -1
        : -9;
    final hy = pose == 3
        ? -7
        : pose == 0
        ? -14
        : -12;
    poly([(hx - 5, hy - 2), (hx - 5, hy - 8), (hx - 1, hy - 4)], fur);
    poly([(hx + 5, hy - 2), (hx + 5, hy - 8), (hx + 1, hy - 4)], fur);
    disc(hx, hy, 5.6, 4.6, fur);
    disc(hx, hy + 2, 2.4, 1.6, light);
    for (final s in const [-1, 1]) {
      if (shut) {
        rect(hx + s * 3 - 1, hy, 3, 1, _Art.goldLight);
      } else {
        rect(hx + s * 3 - (s < 0 ? 1 : 0), hy - 1, 2, 3, _Art.goldLight);
        dot(hx + s * 3 - (s < 0 ? 1 : 0) + (look > 0 ? 1 : 0), hy, _Art.ink);
      }
    }
    dot(hx, hy + 2, _Art.pink);
    if (paw > 0) line(hx + 5, -4, hx + 5 + paw, -6, fur, width: 3);
  }

  // ---- recado, conserto e o que trava

  void letter({bool sealed = false}) {
    rect(-8, -11, 16, 11, _Art.paper);
    path(const [(-8, -11), (0, -5), (7, -11)], _Art.paperDeep);
    rect(-8, -1, 16, 1, _Art.paperDark);
    if (sealed) {
      disc(0, -5, 2.6, 2.6, _Art.red);
      dot(-1, -6, _Art.redLight);
    }
  }

  /// O passarinho: parado ou batendo asa; olha para a esquerda.
  void bird(int beat, {bool flying = false}) {
    poly(const [(4, -7), (12, -10), (12, -5)], _Art.blueDark);
    disc(0, -6, 6, 5, _Art.blue);
    disc(1, -4, 4, 3, _Art.white);
    disc(-4, -11, 4, 3.8, _Art.blue);
    dot(-5, -12, _Art.eye);
    poly(const [(-8, -12), (-11, -10), (-8, -9)], _Art.ember);
    if (flying) {
      final up = beat % 4 < 2;
      poly([(-1, -8), (5, -8), (6, up ? -18 : 2)], _Art.blueLight);
    } else {
      disc(2, -7, 4, 2.4, _Art.blueLight);
      rect(-1, -1, 1, 2, _Art.ember);
      rect(2, -1, 1, 2, _Art.ember);
    }
  }

  void horn() {
    poly(
      const [(-14, -2), (6, -5), (14, -10), (14, 6), (6, 3), (-14, 1)], //
      _Art.gold,
    );
    poly(
      const [(-14, -2), (6, -5), (14, -10), (14, -5), (6, -2), (-14, -1)], //
      _Art.goldLight,
    );
    rect(-16, -3, 3, 5, _Art.goldDark);
    rect(13, -10, 2, 16, _Art.goldDark);
    poly(const [(-6, 1), (4, 2), (3, 12), (-1, 9), (-5, 12)], _Art.red);
  }

  void plane() {
    poly(const [(-10, 0), (10, -5), (-4, 4)], _Art.white);
    poly(const [(-10, 0), (10, -5), (-6, -3)], _Art.smoke);
    poly(const [(-4, 4), (10, -5), (-2, 0)], _Art.smokeDark);
  }

  void patch(int color) {
    rect(-5, -4, 10, 8, color);
    for (var i = -4; i <= 4; i += 2) {
      dot(i, -4, _Art.white);
      dot(i, 3, _Art.white);
    }
    dot(-5, -1, _Art.white);
    dot(4, -1, _Art.white);
  }

  /// A corda com o nó; [tight] de 0 a 1 e [mess] quantas voltas.
  void knot(double tight, int mess) {
    final r = 9 - tight * 3;
    for (var i = 0; i < mess; i++) {
      final a = i * 1.9;
      final pts = <(num, num)>[
        for (var j = 0; j <= 10; j++)
          (
            cos(a) * 3 + cos(j * pi / 5 + a) * r,
            sin(a) * 2 + sin(j * pi / 5 + a) * r * .62,
          ),
      ];
      path(pts, i.isEven ? _Art.woodLight : _Art.rope, width: 3);
      path(pts, _Art.wood);
    }
  }

  void door(int locks, {double ajar = 0}) {
    rect(-17, -46, 34, 46, _Art.woodDeep);
    if (ajar > 0) rect(-14, -43, 28, 43, _Art.goldLight);
    final w = (28 * (1 - ajar * .7)).round();
    rect(-14, -43, w, 43, _Art.wood);
    for (var x = 7; x < w; x += 7) {
      rect(-14 + x, -43, 1, 43, _Art.woodDark);
    }
    rect(-14, -38, w, 3, _Art.steelDark);
    rect(-14, -8, w, 3, _Art.steelDark);
    for (var i = 0; i < locks; i++) {
      final x = 7, y = -20 - i * 9;
      ring(x, y - 3, 3, 1.2, _Art.steelLight);
      rect(x - 4, y - 2, 8, 6, _Art.gold);
      rect(x - 1, y, 2, 2, _Art.ink);
    }
    if (locks == 0) disc(-14 + w - 5, -20, 1.8, 1.8, _Art.gold);
  }

  void shard(int i) => poly([
    (-2 - i % 2, 0), (1, -3), (3, 1 + i % 2), //
  ], i.isEven ? _Art.red : _Art.redLight);
}
