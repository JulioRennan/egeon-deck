import 'dart:math';
import 'dart:typed_data';

import '../../../../theme/egeon_duo_art.dart';
import 'duo_face.dart';
import 'duo_stage.dart';

enum DuoEyes { open, shut, happy, low, wide, half, tight, dizzy, star }

enum DuoMouth { rest, line, small, open, big, grin, wavy, sad, blow, chew }

enum DuoPaw { fist, flat, open, point }

/// O lado da tela, não o dele.
enum Side {
  left(-1),
  right(1);

  const Side(this.sign);

  final int sign;
}

double ease(num t) {
  final c = t.clamp(0, 1).toDouble();
  return c * c * (3 - 2 * c);
}

double mix(num a, num b, num t) => a + (b - a) * t.toDouble();

/// O valor no quadro [i] de um caminho marcado por (quadro, valor).
double keys(num i, List<(num, num)> marks) {
  if (i <= marks.first.$1) return marks.first.$2.toDouble();
  for (var k = 1; k < marks.length; k++) {
    final (from, a) = marks[k - 1];
    final (to, b) = marks[k];
    if (i < to) return mix(a, b, ease((i - from) / (to - from)));
  }
  return marks.last.$2.toDouble();
}

(double, double) route(num i, List<(num, num, num)> marks) => (
  keys(i, [for (final m in marks) (m.$1, m.$2)]),
  keys(i, [for (final m in marks) (m.$1, m.$3)]),
);

/// De quanto um ponto do retrato sai do lugar: é o que bate asa, abana rabo e
/// derrete.
typedef DuoBend = (num, num) Function(int x, int y);

/// A cara de uma cabeça só, para quem tem três.
class DuoHead {
  const DuoHead({
    this.eyes = DuoEyes.open,
    this.mouth = DuoMouth.rest,
    this.look = (0, 0),
  });

  final DuoEyes eyes;
  final DuoMouth mouth;
  final (num, num) look;
}

/// Quanto cada cabeça sai do lugar, para quem tem três. As do lado passam na
/// frente da do meio; a base do pescoço não se mexe.
class DuoNecks {
  const DuoNecks(this.left, this.mid, this.right)
    : neck = 60,
      _top = 25,
      _heads = const (34, 58),
      _throats = const (37, 56);

  /// As do cérbero são mais juntas: as orelhas quase se tocam.
  const DuoNecks.pack(this.left, this.mid, this.right)
    : neck = 55,
      _top = 20,
      _heads = const (31, 62),
      _throats = const (33, 60);

  final (num, num) left, mid, right;
  final int neck;

  /// Acima daqui só existe a do meio.
  final int _top;
  final (int, int) _heads, _throats;

  /// De que ponto do retrato vem ([x], [y]), se for da cabeça [head]: 0 é a da
  /// esquerda, 1 a da direita e 2 a do meio.
  (int, int)? source(int head, int x, int y) {
    final (dx, dy) = switch (head) {
      0 => left,
      1 => right,
      _ => mid,
    };
    final t = min(1, (neck - y) / 14);
    final sx = x - (dx * t).round(), sy = y - (dy * t).round();
    if (sy >= neck) return null;
    final (from, to) = sy < 36 ? _heads : _throats;
    final owner = sy < _top
        ? 2
        : sx < from
        ? 0
        : sx > to
        ? 1
        : 2;
    return owner == head ? (sx, sy) : null;
  }
}

/// O que a mania muda na pose da história em que ela entrou: o que é nulo fica
/// como a história pediu, e o movimento soma.
class DuoMood {
  const DuoMood({
    this.eyes,
    this.mouth,
    this.look,
    this.heads,
    this.x = 0,
    this.y = 0,
    this.nod = 0,
    this.turn = 0,
    this.tilt = 0,
    this.wide = 1,
    this.tall = 1,
    this.blush = 0,
    this.soot = 0,
    this.stone = 0,
    this.spin = 0,
    this.bend,
    this.necks,
    this.veil,
  });

  final DuoEyes? eyes;
  final DuoMouth? mouth;
  final (num, num)? look;
  final List<DuoHead>? heads;
  final num x, y, nod, turn;
  final double tilt, wide, tall, blush, soot, stone, spin;
  final DuoBend? bend;
  final DuoNecks? necks;
  final double Function(int x, int y)? veil;
}

/// O palco com o Duo dentro: a cena pede a pose e o que ele segura.
class DuoScene {
  DuoScene(this.stage, this.face, {this.cast});

  /// De onde vêm os outros rostos, para a raposa que se transforma.
  final DuoFace Function(String id)? cast;

  /// A mania em andamento, por cima do que a história pede.
  DuoMood? mood;

  final _guests = <String, DuoScene>{};

  /// Outro Duo no mesmo palco; sem elenco, é ele mesmo.
  DuoScene guest(String id) => cast == null
      ? this
      : (_guests.putIfAbsent(id, () => DuoScene(stage, cast!(id)))
          ..frame = frame);

  /// Onde começa o tampo do balcão.
  static const desk = 72;

  final DuoStage stage;
  final DuoFace face;

  /// O quadro da história: a respiração e as piscadas saem dele.
  int frame = 0;

  final _work = Uint8List(DuoStage.size * DuoStage.size * 4);

  num _x = 0, _y = 0, _turn = 0, _nod = 0;
  double _lean = 0, _tilt = 0, _wide = 1, _tall = 1;
  int _breath = 0;

  /// Desenha o Duo. [held] é quanto do objeto dele está na mão: 1 no retrato
  /// parado, 0 com o balcão montado.
  void me({
    num x = 0,
    num y = 0,
    double lean = 0,
    double tilt = 0,
    num turn = 0,
    num nod = 0,
    double wide = 1,
    double tall = 1,
    DuoEyes eyes = DuoEyes.open,
    DuoEyes? other,
    (num, num) look = (0, 0),
    DuoMouth mouth = DuoMouth.rest,
    double held = 0,
    double blush = 0,
    double soot = 0,
    double stone = 0,
    double spin = 0,
    List<DuoHead>? heads,
    DuoBend? bend,
    DuoNecks? necks,
    double Function(int x, int y)? veil,
    bool still = false,
    bool stool = true,
  }) {
    if (mood case final m?) {
      eyes = m.eyes ?? eyes;
      if (m.eyes != null) other = null;
      mouth = m.mouth ?? mouth;
      look = m.look ?? look;
      heads = m.heads ?? heads;
      x += m.x;
      y += m.y;
      nod += m.nod;
      turn += m.turn;
      tilt += m.tilt;
      wide *= m.wide;
      tall *= m.tall;
      blush = max(blush, m.blush);
      soot = max(soot, m.soot);
      stone = max(stone, m.stone);
      spin += m.spin;
      bend = m.bend ?? bend;
      necks = m.necks ?? necks;
      veil = m.veil ?? veil;
    }
    _bend = bend;
    _necks = necks;
    _veil = veil;
    _spin = spin;
    _x = x;
    _y = y - face.rig.lift * (1 - held);
    _lean = lean;
    _tilt = tilt;
    _turn = turn;
    _nod = nod;
    _wide = wide;
    _tall = tall;
    final phase = frame % 32;
    _breath = !still && phase >= 14 && phase < 28 ? 1 : 0;
    // Só os que ficam com o pé acima do balcão; nos outros o corpo já cobre.
    if (stool && face.rig.lift > 8 && held < 1) _stool(1 - held);
    _work.setAll(0, face.body);
    if (soot > 0) _soot(soot);
    for (final (i, eye) in face.rig.eyes.indexed) {
      final head = i ~/ 2;
      final beat = (frame + 24 + head * 11) % 41;
      final blink = !still && eyes == DuoEyes.open && beat < 2;
      final own = heads != null && head < heads.length ? heads[head] : null;
      final state = own?.eyes ?? (i.isOdd && other != null ? other : eyes);
      _eye(
        eye,
        blink ? DuoEyes.shut : state,
        own?.look ?? look,
        i.isOdd,
        soot > .5,
      );
      if (blush > 0) {
        final (ex, ey, w, h) = eye;
        for (var k = 0; k < 6; k++) {
          _set(
            ex + (i.isOdd ? w - 1 : -2) + k % 3,
            ey + h + 1 + k ~/ 3,
            EgeonDuoArt.red,
            blush * .45,
          );
        }
      }
    }
    _mouths(mouth, heads);
    if (stone > 0) _stone(stone);
    _dull = stone;
    _paint(_work, 0);
    _base = null;
    if (held > 0) _paint(face.held, (1 - held) * 34);
  }

  DuoBend? _bend;
  DuoNecks? _necks;
  double Function(int x, int y)? _veil;
  double _spin = 0;

  /// O balcão vazio: o que mudou depois disso são os objetos e os braços.
  Uint8List? _base;

  /// Repinta os objetos que estão perto de um ponto: é o que tosta, congela e
  /// petrifica sem a história saber.
  void things(
    num x,
    num y,
    num reach,
    int Function(int color, int x, int y, double near) paint,
  ) {
    final base = _base, now = stage.rgba;
    if (base == null) return;
    for (var j = 0; j < DuoStage.size; j++) {
      for (var i = 0; i < DuoStage.size; i++) {
        final far = sqrt((i - x) * (i - x) + (j - y) * (j - y)) / reach;
        if (far >= 1) continue;
        final at = (j * DuoStage.size + i) * 4;
        if (now[at + 3] == 0) continue;
        if (now[at] == base[at] &&
            now[at + 1] == base[at + 1] &&
            now[at + 2] == base[at + 2]) {
          continue;
        }
        final color = paint(
          now[at] << 16 | now[at + 1] << 8 | now[at + 2],
          i,
          j,
          1 - far,
        );
        now[at] = (color >> 16) & 0xff;
        now[at + 1] = (color >> 8) & 0xff;
        now[at + 2] = color & 0xff;
      }
    }
  }

  /// Faz pular o que está em cima do balcão.
  void hop(num up) {
    final base = _base, dy = up.round();
    if (base == null || dy == 0) return;
    const size = DuoStage.size;
    final now = Uint8List.fromList(stage.rgba);
    for (var pass = 0; pass < 2; pass++) {
      for (var j = 0; j < size; j++) {
        for (var i = 0; i < size; i++) {
          final at = (j * size + i) * 4;
          if (now[at] == base[at] &&
              now[at + 1] == base[at + 1] &&
              now[at + 2] == base[at + 2]) {
            continue;
          }
          if (pass == 0) {
            stage.rgba.setRange(at, at + 4, base, at);
          } else if (j - dy >= 0 && j - dy < size) {
            final to = ((j - dy) * size + i) * 4;
            stage.rgba.setRange(to, to + 4, now, at);
          }
        }
      }
    }
  }

  /// Só um pedaço do retrato, sem pose: a casca, o rabo.
  void part(
    bool Function(int x, int y, int color) keep, {
    num x = 0,
    num y = 0,
  }) {
    for (var j = 0; j < DuoStage.size; j++) {
      for (var i = 0; i < DuoStage.size; i++) {
        final at = (j * DuoStage.size + i) * 4;
        if (face.body[at + 3] == 0) continue;
        final color =
            face.body[at] << 16 | face.body[at + 1] << 8 | face.body[at + 2];
        if (keep(i, j, color)) stage.dot(i + x, j + y, color);
      }
    }
  }

  /// Repinta o Duo como está, por cima de tudo, só onde [veil] deixa.
  void again(double Function(int x, int y) veil) {
    _veil = veil;
    _paint(_work, 0);
  }

  /// Para onde foi um ponto do retrato na pose atual.
  (double, double) spot(num sx, num sy) {
    var y = sy.toDouble(), x = sx.toDouble();
    final lean = (DuoStage.size - y) * _lean;
    if (y <= face.rig.neck) {
      x += (face.rig.neck - y) * _tilt + _turn;
      y += _nod;
    }
    if (y <= _waist) y -= _breath;
    x += lean;
    final middle = face.rig.middle;
    return (
      middle + (x - middle) * _wide + _x,
      DuoStage.size - (DuoStage.size - y) * _tall + _y,
    );
  }

  (double, double) get mouth =>
      spot(face.rig.mouths.first.$1, face.rig.mouths.first.$2);

  (double, double) get crown => spot(face.rig.middle, face.crown);

  /// A beira da cabeça na altura dos olhos, onde a mão em concha encosta.
  (double, double) ear(Side side) {
    final (_, y, _, h) = face.rig.eyes.first;
    return spot(face.rig.middle + side.sign * face.cheek(side.sign), y + h);
  }

  static const _waist = 76;

  void _paint(Uint8List from, num drop) {
    const size = DuoStage.size;
    final rig = face.rig;
    final left = stage.left, top = stage.top;
    for (var y = top; y < top + size; y++) {
      final row = size - (size - (y - _y - drop)) / _tall + _breath;
      num source;
      num shift;
      final head = row - _nod;
      if (drop == 0 && head <= rig.neck) {
        source = head;
        shift = (rig.neck - head) * _tilt + _turn;
      } else {
        source = row <= _waist ? row : max(_waist, row - _breath);
        shift = 0;
      }
      final j = source.round();
      if (j < 0 || j >= size) continue;
      shift += (size - j) * _lean;
      final start = _x + shift;
      // De costas o rosto some; de lado a cabeça fica estreita.
      final face = drop == 0 && head <= rig.neck ? cos(_spin * 2 * pi) : 1.0;
      final wide = _wide * (face.abs() < .3 ? .3 : face.abs());
      for (var x = left; x < left + size; x++) {
        var i = wide == 1
            ? x - start.round()
            : (rig.middle + (x - start - rig.middle) / wide).round();
        var row = j;
        if (_bend != null && drop == 0) {
          final (bx, by) = _bend!(i, j);
          i -= bx.round();
          row -= by.round();
        }
        if (_necks case final necks? when drop == 0 && row < necks.neck) {
          final own = _ownHead(necks, from, i, row);
          if (own == null) continue;
          (i, row) = own;
        }
        if (i < 0 || i >= size || row < 0 || row >= size) continue;
        final at = (row * size + i) * 4;
        final alpha = from[at + 3];
        if (alpha == 0) continue;
        final veil = _veil?.call(x, y) ?? 1;
        if (veil <= 0) continue;
        stage.dot(
          x,
          y,
          face < 0 && _inFace(i, row)
              ? _nape
              : from[at] << 16 | from[at + 1] << 8 | from[at + 2],
          alpha / 255 * veil,
        );
      }
    }
  }

  /// A primeira cabeça que tem tinta nesse ponto.
  (int, int)? _ownHead(DuoNecks necks, Uint8List from, int x, int y) {
    for (var head = 0; head < 3; head++) {
      final own = necks.source(head, x, y);
      if (own == null) continue;
      final (sx, sy) = own;
      if (sx < 0 || sx >= DuoStage.size || sy < 0) continue;
      if (from[(sy * DuoStage.size + sx) * 4 + 3] > 0) return own;
    }
    return null;
  }

  void _set(int x, int y, int color, [double alpha = 1]) {
    if (x < 0 || y < 0 || x >= DuoStage.size || y >= DuoStage.size) return;
    final at = (y * DuoStage.size + x) * 4;
    if (_work[at + 3] == 0) return;
    for (final (k, shift) in const [(0, 16), (1, 8), (2, 0)]) {
      _work[at + k] = mix(
        _work[at + k],
        (color >> shift) & 0xff,
        alpha,
      ).round();
    }
  }

  /// A roda do rosto, que de costas vira nuca.
  bool _inFace(int x, int y) {
    final (_, ey, _, _) = face.rig.eyes.first;
    final dx = (x - face.rig.middle) / 20, dy = (y - ey - 5) / 18;
    return dx * dx + dy * dy < 1;
  }

  late final int _nape = () {
    final at = ((face.crown + 5) * DuoStage.size + face.rig.middle) * 4;
    return face.body[at] << 16 | face.body[at + 1] << 8 | face.body[at + 2];
  }();

  void _stone(double amount) {
    for (var at = 0; at < _work.length; at += 4) {
      if (_work[at + 3] == 0) continue;
      final light = duoGray(_work[at], _work[at + 1], _work[at + 2]);
      final grain = (duoNoise(at, 9) - .5) * 12;
      for (final (k, tone) in const [(0, 0), (1, 1), (2, 7)]) {
        _work[at + k] = mix(
          _work[at + k],
          light + tone + grain,
          amount,
        ).round().clamp(0, 255);
      }
    }
  }

  void _soot(double amount) {
    final (_, ey, _, _) = face.rig.eyes.first;
    for (var y = 0; y <= face.rig.neck; y++) {
      for (var x = 0; x < DuoStage.size; x++) {
        final side = max(0, (x - face.rig.middle).abs() - 17) / 7;
        final far = max(side, max(0, (y - ey - 6).abs() - 9) / 10);
        if (duoNoise(x, y) < far) continue;
        _set(x, y, EgeonDuoArt.soot, amount * .82);
      }
    }
  }

  void _patch(Uint8List from, int x, int y, int w, int h, int dx, int dy) {
    for (var j = y; j < y + h; j++) {
      for (var i = x; i < x + w; i++) {
        if (i < 0 || j < 0 || i >= DuoStage.size || j >= DuoStage.size) {
          continue;
        }
        final at = (j * DuoStage.size + i) * 4;
        if (from[at + 3] == 0) continue;
        _set(i + dx, j + dy, from[at] << 16 | from[at + 1] << 8 | from[at + 2]);
      }
    }
  }

  void _eye(
    (int, int, int, int) eye,
    DuoEyes state,
    (num, num) look,
    bool second,
    bool lit,
  ) {
    final (x, y, w, h) = eye;
    final dx = look.$1.round(), dy = look.$2.round();
    final dark = lit ? EgeonDuoArt.white : EgeonDuoArt.eye;
    final low = y + h ~/ 2;
    void box(int bx, int by, int bw, int bh) {
      for (var j = by; j < by + bh; j++) {
        for (var i = bx; i < bx + bw; i++) {
          _set(i, j, dark);
        }
      }
    }

    void dots(List<(int, int)> at) {
      for (final (i, j) in at) {
        _set(x + w ~/ 2 + i, low + j, dark);
      }
    }

    switch (state) {
      case DuoEyes.open when !lit:
        _patch(face.eyes, x - 1, y - 1, w + 2, h + 2, dx, dy);
      case DuoEyes.open:
        box(x + dx, y + dy, w, h);
      case DuoEyes.wide:
        box(x + dx, y - 1 + dy, w, h + 2);
        for (var j = 0; j < 2; j++) {
          _set(
            x + w ~/ 2 + dx,
            y + j + dy,
            lit ? EgeonDuoArt.eye : EgeonDuoArt.white,
          );
        }
      case DuoEyes.shut:
        box(x - 1, low + 1, w + 2, 1);
      case DuoEyes.happy:
        dots(const [(-2, 1), (-1, 0), (0, -1), (1, 0), (2, 1)]);
        dots(const [(-1, -1), (1, -1)]);
      case DuoEyes.low:
        dots(const [(-2, 0), (-1, 1), (0, 2), (1, 1), (2, 0), (-1, 2), (1, 2)]);
      case DuoEyes.half:
        box(x + dx, low + dy, w, h - h ~/ 2);
        box(x - 1, low - 1, w + 2, 1);
      case DuoEyes.tight:
        final s = second ? -1 : 1;
        dots([(-s, -2), (0, -1), (s, 0), (0, 1), (-s, 2), (s, -1), (s, 1)]);
      case DuoEyes.dizzy:
        dots(const [
          (-2, -2), (-1, -1), (0, 0), (1, 1), (2, 2), //
          (2, -2), (1, -1), (-1, 1), (-2, 2),
        ]);
      case DuoEyes.star:
        const star = [
          (0, -3), (0, -2), (-3, -1), (-2, -1), (-1, -1), (0, -1), (1, -1), //
          (2, -1), (3, -1), (-2, 0), (-1, 0), (0, 0), (1, 0), (2, 0),
          (-1, 1), (0, 1), (1, 1), (-2, 2), (-1, 2), (1, 2), (2, 2),
        ];
        // Com contorno: num rosto dourado a estrela sumiria.
        for (final (i, j) in star) {
          for (final (a, b) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
            _set(x + w ~/ 2 + i + a, low + j + b, EgeonDuoArt.ink);
          }
        }
        for (final (i, j) in star) {
          _set(
            x + w ~/ 2 + i,
            low + j,
            j < 0 ? EgeonDuoArt.goldLight : EgeonDuoArt.gold,
          );
        }
    }
  }

  late final int _mouthColor = () {
    var best = EgeonDuoArt.ink, light = 999;
    for (var at = 0; at < face.mouth.length; at += 4) {
      if (face.mouth[at + 3] == 0) continue;
      final sum = face.mouth[at] + face.mouth[at + 1] + face.mouth[at + 2];
      if (sum >= light) continue;
      light = sum;
      best =
          face.mouth[at] << 16 | face.mouth[at + 1] << 8 | face.mouth[at + 2];
    }
    return duoMix(best, EgeonDuoArt.ink, .35);
  }();

  void _mouths(DuoMouth all, List<DuoHead>? heads) {
    final dark = _mouthColor;
    final inside = duoMix(EgeonDuoArt.redDark, EgeonDuoArt.ink, .35);
    for (final (head, (x, y)) in face.rig.mouths.indexed) {
      final state = heads != null && head < heads.length
          ? heads[head].mouth
          : all;
      if (state == DuoMouth.rest) {
        // Só o traço desta cabeça: as outras podem estar de boca aberta.
        final one = face.rig.mouths.length == 1;
        _patch(
          face.mouth,
          one ? 0 : x - 11,
          one ? 0 : y - 9,
          one ? DuoStage.size : 23,
          one ? DuoStage.size : 19,
          0,
          0,
        );
        continue;
      }
      void dots(List<(int, int)> at, [int? color]) {
        for (final (i, j) in at) {
          _set(x + i, y + j, color ?? dark);
        }
      }

      switch (state) {
        case DuoMouth.rest:
          break;
        case DuoMouth.line:
          dots(const [(-2, 0), (-1, 0), (0, 0), (1, 0), (2, 0)]);
        case DuoMouth.small:
          dots(const [(0, -1), (-1, 0), (1, 0), (0, 1), (-1, 1), (1, 1)]);
          dots(const [(-1, -1), (1, -1)]);
          dots(const [(0, 0)], inside);
        case DuoMouth.open:
          for (var j = -1; j <= 2; j++) {
            final half = j == 2 ? 1 : 2;
            for (var i = -half; i <= half; i++) {
              dots([(i, j)], j < 1 ? dark : inside);
            }
          }
          dots(const [(-1, 2), (0, 2), (1, 2)], EgeonDuoArt.redLight);
        case DuoMouth.big:
          for (var j = -2; j <= 3; j++) {
            final half = j == 3
                ? 1
                : j == 2
                ? 2
                : 3;
            for (var i = -half; i <= half; i++) {
              dots([(i, j)], j < 0 ? dark : inside);
            }
          }
          dots(const [
            (-1, 2), (0, 2), (1, 2), (0, 3), (-1, 3), (1, 3), //
          ], EgeonDuoArt.redLight);
        case DuoMouth.grin:
          dots(const [
            (-4, -1), (-3, 0), (-2, 1), (-1, 1), (0, 1), (1, 1), (2, 1), //
            (3, 0), (4, -1),
          ]);
        case DuoMouth.wavy:
          dots(const [(-3, 1), (-2, 0), (-1, 0), (0, 1), (1, 1), (2, 0)]);
          dots(const [(3, 0)]);
        case DuoMouth.sad:
          dots(const [(-3, 2), (-2, 1), (-1, 0), (0, 0), (1, 0), (2, 1)]);
          dots(const [(3, 2)]);
        case DuoMouth.blow:
          dots(const [(0, 0), (1, 0), (0, 1), (1, 1)]);
        case DuoMouth.chew:
          final s = (frame + head * 2) % 6 < 3 ? -1 : 1;
          dots([(-1 + s, 0), (s, 0), (1 + s, 0), (2 * s, 1)]);
      }
    }
  }

  void _stool(double up) {
    final top = 92 - 30 * up, x = face.rig.middle + _x;
    stage
      ..rect(x - 21, top + 5, 42, 30, EgeonDuoArt.woodDark)
      ..rect(x - 22, top, 44, 6, EgeonDuoArt.red)
      ..rect(x - 22, top, 44, 2, EgeonDuoArt.redLight)
      ..rect(x - 22, top + 6, 44, 1, EgeonDuoArt.gold);
  }

  /// O balcão, que sobe de baixo; [up] vai de 0 a 1.
  void counter([double up = 1]) {
    sink = 64 * (1 - up);
    final y = desk + (22 * (1 - up)).round();
    const size = DuoStage.size;
    stage
      ..rect(0, y - 1, size, 1, EgeonDuoArt.woodDeep)
      ..rect(0, y, size, 4, EgeonDuoArt.woodLight)
      ..rect(
        0,
        y,
        size,
        1,
        duoMix(EgeonDuoArt.woodLight, EgeonDuoArt.bright, .25),
      )
      ..rect(0, y + 4, size, 1, EgeonDuoArt.woodDeep)
      ..rect(0, y + 5, size, 22, EgeonDuoArt.wood)
      ..rect(0, y + 5, size, 2, EgeonDuoArt.woodDark);
    for (var x = 5; x < size; x += 16) {
      stage.rect(x, y + 5, 1, 22, EgeonDuoArt.woodDark);
    }
    for (var i = 0; i < 26; i++) {
      final x = (duoNoise(i, 3) * size).floor();
      stage.rect(
        x,
        y + 1 + (duoNoise(i, 4) * 3).floor(),
        3 + i % 4,
        1,
        EgeonDuoArt.wood,
        .5,
      );
    }
    if (mood != null) _base = Uint8List.fromList(stage.rgba);
  }

  /// A pose já com o balcão montado, como quase toda cena pede.
  void sit({
    num x = 0,
    num y = -6,
    double lean = 0,
    double tilt = 0,
    num turn = 0,
    num nod = 0,
    double wide = 1,
    double tall = 1,
    DuoEyes eyes = DuoEyes.open,
    DuoEyes? other,
    (num, num) look = (0, 0),
    DuoMouth mouth = DuoMouth.rest,
    double blush = 0,
    double soot = 0,
    double stone = 0,
    double spin = 0,
    List<DuoHead>? heads,
    DuoBend? bend,
    DuoNecks? necks,
    double Function(int x, int y)? veil,
    bool stool = true,
  }) {
    me(
      x: x,
      y: y,
      lean: lean,
      tilt: tilt,
      turn: turn,
      nod: nod,
      wide: wide,
      tall: tall,
      eyes: eyes,
      other: other,
      look: look,
      mouth: mouth,
      blush: blush,
      soot: soot,
      stone: stone,
      spin: spin,
      heads: heads,
      bend: bend,
      necks: necks,
      veil: veil,
      stool: stool,
    );
    counter();
  }

  /// Quanto o que está no balcão ainda está abaixo dele, na entrada e na saída.
  double sink = 0;

  /// Um objeto de pé no balcão; [up] o tira do tampo.
  void on(
    void Function() draw,
    num x, {
    num up = 0,
    double turn = 0,
    double scale = 1,
    double? scaleX,
    double alpha = 1,
    bool outline = true,
  }) => stage.put(
    draw,
    x: x,
    y: desk + 2 - up + sink,
    turn: turn,
    scale: scale,
    scaleX: scaleX,
    alpha: alpha,
    outline: outline,
  );

  /// A sombra do que está em cima do balcão.
  void shade(num x, num half, [double alpha = .3]) => stage.rect(
    x - half,
    desk + 1 + sink,
    half * 2,
    2,
    EgeonDuoArt.woodDeep,
    alpha,
  );

  double _dull = 0;

  int _dulled(int color) {
    if (_dull <= 0) return color;
    final gray = duoGray(
      (color >> 16) & 0xff,
      (color >> 8) & 0xff,
      color & 0xff,
    );
    return duoMix(color, gray << 16 | gray << 8 | gray + 4, _dull);
  }

  /// Um braço que sai do ombro e termina com a pata em ([x], [y]).
  void arm(
    Side side,
    num x,
    num y, {
    DuoPaw paw = DuoPaw.fist,
    double turn = 0,
    num bend = 5,
    num drop = 3,
  }) {
    final rig = face.rig;
    final (sx, sy) = spot(rig.middle + side.sign * rig.shoulder, 68);
    final from = (sx, min(sy, desk - 2.0));
    final elbow = (
      (from.$1 + x) / 2 + side.sign * bend,
      (from.$2 + y) / 2 + drop,
    );
    final cloth = rig.sleeve != null;
    final color = _dulled(face.sleeve);
    final light = duoMix(color, EgeonDuoArt.bright, .1);
    final (dx, dy) = (x - elbow.$1, y - elbow.$2);
    final far = max(1, sqrt(dx * dx + dy * dy));
    // A manga para antes da mão; sem isso a pata parece colada no pano.
    final cuff = (x - dx / far * 3.4, y - dy / far * 3.4);
    // O put desenha em volta do meio do palco: por isso o 46.
    stage.put(
      () {
        for (final (a, b) in [(from, elbow), (elbow, cuff)]) {
          stage.line(
            a.$1 - 46,
            a.$2 - 46,
            b.$1 - 46,
            b.$2 - 46,
            color,
            width: cloth ? 8 : 6,
          );
        }
        stage.line(
          elbow.$1 - 46,
          elbow.$2 - 48,
          cuff.$1 - 46,
          cuff.$2 - 48,
          light,
          width: 2,
        );
      },
      x: 46,
      y: 46,
    );
    if (cloth) {
      final trim = duoMix(color, EgeonDuoArt.ink, .28);
      stage.put(() => stage.disc(0, 0, 3.6, 3.6, trim), x: cuff.$1, y: cuff.$2);
    }
    this.paw(x, y, paw, side: side, turn: turn);
  }

  /// Só a pata, para quando o braço fica atrás do balcão.
  void paw(num x, num y, DuoPaw paw, {required Side side, double turn = 0}) {
    final color = _dulled(face.paw);
    final light = duoMix(color, EgeonDuoArt.bright, .22);
    final dark = duoMix(color, EgeonDuoArt.ink, .35);
    stage.put(
      () {
        switch (paw) {
          case DuoPaw.fist:
            stage
              ..disc(0, 0, 3.6, 3.3, color)
              ..disc(-.5, -1, 2, 1.2, light)
              ..rect(-1, 1, 1, 2, dark)
              ..rect(1, 1, 1, 2, dark);
          case DuoPaw.flat:
            stage
              ..disc(0, 0, 4.6, 2.6, color)
              ..disc(0, -1, 3, 1, light)
              ..rect(-2, 1, 1, 2, dark)
              ..rect(1, 1, 1, 2, dark);
          case DuoPaw.open:
            stage
              ..disc(0, 0, 3.4, 3.2, color)
              ..disc(-3, -3, 1.4, 1.7, color)
              ..disc(0, -4, 1.4, 1.9, color)
              ..disc(3, -3, 1.4, 1.7, color)
              ..disc(-4 * side.sign, 0, 1.6, 1.2, color)
              ..disc(0, 0, 1.8, 1.5, light);
          case DuoPaw.point:
            stage
              ..disc(0, 1, 3.3, 3, color)
              ..rect(-1, -5, 2, 5, color)
              ..disc(0, 1, 1.6, 1.2, light);
        }
      },
      x: x,
      y: y,
      turn: turn,
    );
  }
}
