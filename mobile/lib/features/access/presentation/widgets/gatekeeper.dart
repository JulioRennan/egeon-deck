import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// O mago no portão. Trancado, ele ergue a mão na frente da barreira; sem senha
/// no celular, barra com o cajado uma passagem que ninguém tranca.
class Gatekeeper extends StatefulWidget {
  const Gatekeeper({
    required this.asking,
    required this.noPassword,
    required this.leaving,
    super.key,
  });

  /// O pedido de biometria está na tela. Se ele acaba em nada, o mago nega.
  final bool asking;
  final bool noPassword;

  /// De 0 a 1, a passagem se abrindo: o mago ergue o cajado e bate no chão, a
  /// barreira se desfaz, ele dá licença e quem olha atravessa o portão.
  final Animation<double> leaving;

  static const height = 320.0;

  @override
  State<Gatekeeper> createState() => _GatekeeperState();
}

class _GatekeeperState extends State<Gatekeeper>
    with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 9600),
  )..addListener(_tick);

  /// O quadro da cena. Anda a 10 por segundo, como pixel art, e só então ela
  /// se redesenha.
  final _beat = ValueNotifier(0);

  /// Quantos quadros ainda dura o "não".
  var _refusing = 0;
  _Art? _art = _Art.loaded;

  Future<void> _load() async {
    final art = await _Art.load();
    if (mounted) setState(() => _art = art);
  }

  void _tick() {
    final beat = (_loop.value * _Scene.beats).floor();
    if (beat == _beat.value) return;
    if (_refusing > 0 && --_refusing == 0) setState(() {});
    _beat.value = beat;
  }

  @override
  void didUpdateWidget(Gatekeeper old) {
    super.didUpdateWidget(old);
    if (widget.noPassword && !old.noPassword && _loop.isAnimating) {
      // A história do cadeado começa do começo.
      _loop.value = 0;
      unawaited(_loop.repeat());
    }
    if (widget.asking || widget.noPassword) {
      _refusing = 0;
    } else if (old.asking && _loop.isAnimating) {
      _refusing = 18;
    }
  }

  @override
  void initState() {
    super.initState();
    if (_art == null) unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      unawaited(_loop.repeat());
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: Gatekeeper.height,
      child: _art == null
          ? null
          : RepaintBoundary(
              child: CustomPaint(
                painter: _Scene(
                  art: _art!,
                  noPassword: widget.noPassword,
                  refusing: _refusing > 0,
                  beat: _beat,
                  leaving: widget.leaving,
                ),
              ),
            ),
    ),
  );
}

/// As camadas da cena, todas sobre o mesmo quadro de 540 × 593.
class _Art {
  const _Art(
    this.gate,
    this.portal,
    this.mage,
    this.tinker,
    this.chain,
    this.padlock,
  );

  final ui.Image gate;

  /// Os 24 quadros da barreira, em 6 colunas, na grade de pixels da arte.
  final ui.Image portal;

  /// As poses de [_Pose], em 4 colunas, com os pés sempre no mesmo ponto: as de
  /// quem guarda a barreira e as de quem se vê com o cadeado quebrado.
  final ui.Image mage;
  final ui.Image tinker;
  final ui.Image chain;

  /// Só o cadeado, sem o quadro da cena em volta.
  final ui.Image padlock;

  /// Fica para a próxima vez que o app trancar.
  static _Art? loaded;

  static Future<_Art> load() async {
    final [gate, portal, mage, tinker, chain, padlock] = await Future.wait([
      for (final name in const [
        'gate',
        'portal',
        'mage',
        'tinker',
        'chain',
        'padlock',
      ])
        _image('assets/gate/$name.png'),
    ]);
    return loaded = _Art(gate, portal, mage, tinker, chain, padlock);
  }

  static Future<ui.Image> _image(String asset) async {
    final codec = await ui.instantiateImageCodecFromBuffer(
      await ImmutableBuffer.fromAsset(asset),
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  }
}

enum _Pose {
  stop(0),
  think(1),
  refuse(2),
  raise(3),
  strike(4),
  welcome(5),
  bow(6),
  bar(0, tinker: true),
  inspect(1, tinker: true),
  squeeze(2, tinker: true),
  strain(3, tinker: true),
  surprise(4, tinker: true),
  shrug(5, tinker: true),
  point(6, tinker: true),
  pointAgain(7, tinker: true);

  const _Pose(this.cell, {this.tinker = false});

  /// A posição na folha.
  final int cell;
  final bool tinker;

  Size get size => tinker ? const Size(340, 362) : const Size(330, 396);

  /// Onde ficam os pés dentro da pose, e quanto ela cresce na cena: o mago tem
  /// a mesma altura nas duas folhas.
  Offset get feet => tinker ? const Offset(170, 354) : const Offset(165, 388);
  double get grow => tinker ? 1.08 : 1.17;

  /// Os olhos, e a pele entre eles que os cobre na piscada.
  List<Offset> get eyes => tinker
      ? const [Offset(148, 136), Offset(189, 136)]
      : const [Offset(148, 171), Offset(184, 171)];
  Offset get skin => tinker ? const Offset(168, 132) : const Offset(165, 170);
}

class _Scene extends CustomPainter {
  _Scene({
    required this.art,
    required this.noPassword,
    required this.refusing,
    required this.beat,
    required this.leaving,
  }) : super(repaint: Listenable.merge([beat, leaving]));

  final _Art art;
  final bool noPassword;
  final bool refusing;
  final ValueNotifier<int> beat;
  final Animation<double> leaving;

  static const beats = 96;
  static const _frames = 24;
  static const _size = Size(540, 593);
  static const _cell = 5.0;
  static const _feet = Offset(270, 562);
  static const _passage = Rect.fromLTRB(95, 80, 445, 555);
  static const _flames = [Offset(61, 250), Offset(478, 250)];

  static final _layer = Paint()..filterQuality = FilterQuality.medium;
  static final _pixel = Paint()..filterQuality = FilterQuality.none;

  /// Um número entre 0 e 1 sempre igual para o mesmo quadradinho.
  static double _grain(int x, int y) {
    final n = math.sin(x * 127.1 + y * 311.7) * 43758.5453;
    return n - n.floorToDouble();
  }

  static double _span(double t, double from, double to) =>
      ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final gone = leaving.value;
    final scale = math.min(
      size.width / _size.width,
      size.height / _size.height,
    );
    final walk = Curves.easeInCubic.transform(_span(gone, 0.72, 1));
    canvas
      ..save()
      ..translate(
        (size.width - _size.width * scale) / 2,
        (size.height - _size.height * scale) / 2,
      )
      ..scale(scale)
      ..translate(270, 330)
      ..scale(1 + walk * 4)
      ..translate(-270, -330)
      ..drawImage(art.gate, Offset.zero, _layer);
    _torches(canvas);
    if (noPassword) {
      canvas.drawImage(art.chain, Offset.zero, _layer);
      if (gone > 0) _padlock(canvas, _padlockFloor);
    } else {
      _barrier(canvas, _span(gone, _hit, 0.6));
    }
    if (gone > 0) {
      _leave(canvas, gone);
    } else {
      _guard(canvas);
    }
    canvas.restore();
  }

  /// Quando o cajado bate no chão, em fração da saída.
  static const _hit = 0.24;

  void _guard(Canvas canvas) {
    final breath = 1 + (math.sin(beat.value / 24 * 2 * math.pi) + 1) * 0.006;
    if (noPassword) return _tinker(canvas, breath);
    if (refusing) {
      final wag = beat.value.isEven ? 0.02 : -0.02;
      return _mage(canvas, _Pose.refuse, lean: wag);
    }
    final thinking = beat.value >= 52 && beat.value < 70;
    _mage(
      canvas,
      thinking ? _Pose.think : _Pose.stop,
      stretch: breath,
      blink: const {9, 44, 46, 60, 84}.contains(beat.value),
    );
    _glint(canvas, const Offset(393, 291), _shine);
  }

  static const _padlockFloor = Offset(354, 484);

  /// Ele acha o cadeado, tenta fechá-lo, o cadeado escapa, e ele aponta para o
  /// aviso embaixo: só o dono do celular resolve.
  void _tinker(Canvas canvas, double breath) {
    final at = beat.value;
    if (at < 20 || at >= 56) {
      // Do peito até o chão, com um quique.
      final fall = _span(at.toDouble(), 56, 61);
      final hop = _span(at.toDouble(), 61, 65);
      final where = at < 56 || at >= 65
          ? _padlockFloor
          : at < 61
          ? Offset.lerp(const Offset(237, 380), _padlockFloor, fall)! -
                Offset(0, math.sin(fall * math.pi) * 90)
          : _padlockFloor - Offset(0, math.sin(hop * math.pi) * 22);
      _tinkerPose(canvas, at, breath);
      return _padlock(canvas, where);
    }
    _tinkerPose(canvas, at, breath);
  }

  void _tinkerPose(Canvas canvas, int at, double breath) {
    final shake = at.isEven ? 1.0 : -1.0;
    switch (at) {
      case < 20:
        _mage(
          canvas,
          _Pose.bar,
          stretch: breath,
          blink: const {9, 11}.contains(at),
        );
      case < 36:
        _mage(canvas, _Pose.inspect, stretch: breath, blink: at == 29);
      case < 46:
        _mage(canvas, _Pose.squeeze, at: Offset(shake, 0));
      case < 56:
        _mage(canvas, _Pose.strain, at: Offset(shake * 2.5, 0));
      case < 63:
        _mage(canvas, _Pose.surprise, stretch: at == 56 ? 1.04 : 1);
        if (at < 58) _glint(canvas, const Offset(270, 420), 5 - (at - 56) * 2);
      case < 75:
        _mage(canvas, _Pose.shrug, stretch: at == 63 ? 1.02 : breath);
      default:
        _mage(
          canvas,
          at ~/ 3 % 2 == 0 ? _Pose.point : _Pose.pointAgain,
          stretch: breath,
          blink: at == 86,
        );
    }
  }

  void _padlock(Canvas canvas, Offset at) =>
      canvas.drawImage(art.padlock, at, _layer);

  int get _shine => switch (beat.value) {
    30 || 34 => 1,
    31 || 33 => 2,
    32 => 3,
    _ => 0,
  };

  void _leave(Canvas canvas, double gone) {
    if (gone < _hit) {
      // Encolhe para pegar impulso e estica com o cajado no alto.
      final up = _span(gone, 0, 0.1);
      _mage(
        canvas,
        up < 0.4 ? _Pose.stop : _Pose.raise,
        stretch: up < 0.4 ? 0.95 : 0.97 + up * 0.05,
      );
      if (up == 1) {
        _glint(canvas, const Offset(273, 143), 2 + (gone * 60).floor() % 3);
      }
      return;
    }
    if (gone < 0.42) {
      final settle = _span(gone, _hit, 0.32);
      _mage(canvas, _Pose.strike, stretch: 0.94 + settle * 0.06);
      return _shock(canvas, _span(gone, _hit, 0.42));
    }
    // Dá licença em dois passinhos e se curva.
    final aside = _span(gone, 0.42, 0.62);
    final hop = (math.sin(aside * 2 * math.pi)).abs() * 10;
    _mage(
      canvas,
      gone < 0.68 ? _Pose.welcome : _Pose.bow,
      at: Offset(Curves.easeOut.transform(aside) * 120, -hop),
    );
  }

  void _mage(
    Canvas canvas,
    _Pose pose, {
    Offset at = Offset.zero,
    double stretch = 1,
    double lean = 0,
    bool blink = false,
  }) {
    final sheet = pose.tinker ? art.tinker : art.mage;
    final size = pose.size;
    final cell =
        Offset(pose.cell % 4 * size.width, pose.cell ~/ 4 * size.height) & size;
    canvas
      ..save()
      ..translate(_feet.dx + at.dx, _feet.dy + at.dy)
      ..rotate(lean)
      ..scale(pose.grow, pose.grow * stretch)
      ..translate(-pose.feet.dx, -pose.feet.dy)
      ..drawImageRect(sheet, cell, Offset.zero & size, _layer);
    if (blink) {
      // A pele por cima de cada olho, e o olho achatado.
      final skin = pose.skin & const Size.square(8);
      for (final center in pose.eyes) {
        final eye = Rect.fromCenter(center: center, width: 16, height: 16);
        canvas
          ..drawImageRect(sheet, skin.shift(cell.topLeft), eye, _pixel)
          ..drawImageRect(
            sheet,
            eye.shift(cell.topLeft),
            Rect.fromCenter(center: center, width: 16, height: 5),
            _pixel,
          );
      }
    }
    canvas.restore();
  }

  /// A batida: um anel de faíscas que se abre a partir da estrela no chão.
  void _shock(Canvas canvas, double spread) {
    final spark = Paint()
      ..color = EgeonColors.dark.attention.withValues(alpha: 1 - spread);
    for (var i = 0; i < 28; i++) {
      final angle = i / 28 * 2 * math.pi;
      final reach = 30 + spread * (170 + _grain(i, 3) * 90);
      final at = Offset(
        math.cos(angle) * reach,
        -math.sin(angle).abs() * reach * 0.8,
      );
      canvas.drawRect(
        _snap(_feet + at) & Size.square(i.isEven ? 5 : 10),
        spark,
      );
    }
    _glint(canvas, _feet.translate(0, -20), 6 - (spread * 7).floor());
  }

  void _torches(Canvas canvas) {
    for (final (i, flame) in _flames.indexed) {
      final flicker = _grain(beat.value, i);
      canvas.drawCircle(
        flame.translate(0, -20),
        74,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(flame.translate(0, -20), 74, [
            EgeonColors.dark.attention.withValues(alpha: 0.10 + flicker * 0.16),
            EgeonColors.dark.attention.withValues(alpha: 0),
          ]),
      );
      // A própria chama do portão, esticada: cobre a parada e lambe para cima.
      final source = Rect.fromLTRB(
        flame.dx - 17,
        flame.dy - 72,
        flame.dx + 17,
        flame.dy,
      );
      canvas.drawImageRect(
        art.gate,
        source,
        Rect.fromLTRB(
          source.left,
          source.top - (flicker * 3).floor() * _cell,
          source.right,
          source.bottom,
        ),
        _pixel,
      );
      for (var ember = 0; ember < 3; ember++) {
        final life = (beat.value / 24 + ember / 3 + i / 5) % 1;
        final sway = math.sin(life * 6 + ember * 2) * 8;
        canvas.drawRect(
          _snap(flame.translate(sway, -60 - life * 70)) & const Size.square(4),
          Paint()
            ..color = EgeonColors.dark.attention.withValues(alpha: 1 - life),
        );
      }
    }
  }

  static Offset _snap(Offset at) => Offset(
    (at.dx / _cell).roundToDouble() * _cell,
    (at.dy / _cell).roundToDouble() * _cell,
  );

  void _barrier(Canvas canvas, double gone) {
    if (gone == 1) return;
    final frame = beat.value % _frames;
    final width = art.portal.width / 6;
    final height = art.portal.height / 4;
    canvas.saveLayer(_passage.inflate(10), Paint());
    canvas.drawImageRect(
      art.portal,
      Rect.fromLTWH(frame % 6 * width, frame ~/ 6 * height, width, height),
      Rect.fromLTWH(0, 0, width * _cell, height * _cell),
      _pixel,
    );
    if (gone > 0) {
      // Abre a partir da batida, com a borda acesa.
      _dissolve(
        canvas,
        _passage.inflate(10),
        gone,
        (at, grain) => (at - _feet).distance / 500 * 0.75 + grain * 0.25,
        EgeonColors.dark.accent,
      );
    }
    canvas.restore();
  }

  /// O brilho em cruz de uma estrela; [reach] é o braço dele, em quadradinhos.
  void _glint(Canvas canvas, Offset at, int reach) {
    if (reach <= 0) return;
    final light = Paint()..color = EgeonColors.dark.textPrimary;
    final long = (reach * 2 + 1) * _cell;
    canvas
      ..drawRect(Rect.fromCenter(center: at, width: long, height: _cell), light)
      ..drawRect(
        Rect.fromCenter(center: at, width: _cell, height: long),
        light,
      );
  }

  /// Apaga a camada quadradinho a quadradinho. [order] diz quando cada um sai;
  /// os que estão saindo acendem na cor [edge].
  void _dissolve(
    Canvas canvas,
    Rect area,
    double gone,
    double Function(Offset at, double grain) order,
    Color edge,
  ) {
    final out = <double>[];
    final lit = <double>[];
    for (var y = area.top ~/ _cell; y * _cell < area.bottom; y++) {
      for (var x = area.left ~/ _cell; x * _cell < area.right; x++) {
        final at = Offset((x + 0.5) * _cell, (y + 0.5) * _cell);
        final left = gone * 1.1 - order(at, _grain(x, y));
        if (left > 0.1) {
          out
            ..add(at.dx)
            ..add(at.dy);
        } else if (left > 0) {
          lit
            ..add(at.dx)
            ..add(at.dy);
        }
      }
    }
    final square = Paint()
      ..strokeWidth = _cell
      ..strokeCap = StrokeCap.square
      ..isAntiAlias = false;
    canvas
      ..drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(lit),
        square
          ..color = edge
          ..blendMode = BlendMode.srcATop,
      )
      ..drawRawPoints(
        ui.PointMode.points,
        Float32List.fromList(out),
        square..blendMode = BlendMode.dstOut,
      );
  }

  @override
  bool shouldRepaint(_Scene old) =>
      old.art != art ||
      old.noPassword != noPassword ||
      old.refusing != refusing ||
      old.leaving != leaving;
}
