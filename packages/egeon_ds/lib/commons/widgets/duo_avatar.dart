import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../theme/egeon_duo_art.dart';
import '../utils/duo_faces.dart';
import '../utils/pixel_motion/duo/duo_states.dart';
import 'duo_player.dart';
import 'moving_avatar.dart';

/// A cor do Duo em toda tela: a do rosto.
Color duoColor(String face) => EgeonDuoArt.faceColors[duoFace(face)]!;

/// O rosto do Duo num disco da cor dele (decisões 140 e 156). Com [state]
/// mostra o que o Duo está fazendo; sem ele, é o retrato parado.
class DuoAvatar extends StatelessWidget {
  const DuoAvatar(this.face, {this.duo, this.state, this.size = 40, super.key})
    : assert((duo == null) == (state == null), 'quem se mexe tem dono');

  final String face;

  /// De quem é: os rostos do mesmo Duo mostram a mesma cena juntos.
  final String? duo;
  final DuoState? state;
  final double size;

  @override
  Widget build(BuildContext context) {
    final id = duoFace(face);
    final color = EgeonDuoArt.faceColors[id]!;
    // O aro fica por fora: a criatura já tem a folga dela para o círculo.
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.2),
        border: Border.all(
          color: color,
          width: size < 20 ? 1 : 1.5,
          strokeAlign: BorderSide.strokeAlignOutside,
        ),
      ),
      child: Semantics(
        image: true,
        label: duoFaces[id],
        child: ClipOval(
          child: _face(id, duo, state),
        ),
      ),
    );
  }
}

Widget _face(String id, String? duo, DuoState? state) => RepaintBoundary(
  child: state == null || !avatarMotion
      ? _Portrait(id)
      : _Moving(duo!, id, state),
);

/// O Duo sem moldura, de pé num palco.
class DuoFigure extends StatelessWidget {
  const DuoFigure(
    this.face, {
    required this.duo,
    required this.state,
    required this.size,
    super.key,
  });

  final String face;
  final String duo;
  final DuoState state;
  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox.square(
      dimension: size,
      child: _face(duoFace(face), duo, state),
    ),
  );
}

class _Moving extends StatefulWidget {
  const _Moving(this.duo, this.face, this.scene);

  final String duo, face;
  final DuoState scene;

  @override
  State<_Moving> createState() => _MovingState();
}

class _MovingState extends State<_Moving> {
  DuoPlayer? _joined;
  var _watching = false;
  var _still = false;

  DuoPlayer get _player => _joined ??= DuoPlayer.of(
    widget.duo,
    face: widget.face,
    state: widget.scene,
    still: _still,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _player.play(widget.face, widget.scene, still: _still);
    _watch(!_still && TickerMode.valuesOf(context).enabled);
  }

  @override
  void didUpdateWidget(_Moving old) {
    super.didUpdateWidget(old);
    if (old.duo == widget.duo) {
      return _player.play(widget.face, widget.scene, still: _still);
    }
    final watching = _watching;
    _watch(false);
    _player.release();
    _joined = null;
    _watch(watching);
  }

  void _watch(bool on) {
    if (on == _watching) return;
    _watching = on;
    on ? _player.watch() : _player.unwatch();
  }

  @override
  void dispose() {
    _watch(false);
    _player.release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.infinite,
      painter: _FramePainter(
        _player.image,
        MediaQuery.devicePixelRatioOf(context),
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.frame, this.ratio) : super(repaint: frame);

  final ValueListenable<ui.Image?> frame;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    final image = frame.value;
    if (image == null) return;
    canvas.drawImageRect(
      image,
      _source,
      Offset.zero & size,
      _brush(size, ratio),
    );
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.frame != frame || old.ratio != ratio;
}

const _source = Rect.fromLTWH(0, 0, DuoSheet.side + 0.0, DuoSheet.side + 0.0);

/// Ampliado, o pixel fica nítido; reduzido, sem filtro ele serrilha.
Paint _brush(Size size, double ratio) => Paint()
  ..filterQuality = size.width * ratio >= DuoSheet.side * 2
      ? FilterQuality.none
      : FilterQuality.medium;

/// A pose parada: a imagem do rosto, com as partes uma sobre a outra.
class _Portrait extends StatefulWidget {
  const _Portrait(this.face);
  final String face;

  @override
  State<_Portrait> createState() => _PortraitState();
}

class _PortraitState extends State<_Portrait> {
  DuoSheet? _sheet;

  @override
  void initState() {
    super.initState();
    _read();
  }

  @override
  void didUpdateWidget(_Portrait old) {
    super.didUpdateWidget(old);
    if (old.face != widget.face) _read();
  }

  void _read() {
    final face = widget.face;
    _sheet = DuoSheet.ready(face) ?? _sheet;
    if (_sheet?.face.id == face) return;
    unawaited(
      DuoSheet.load(face).then((sheet) {
        if (mounted && widget.face == face) setState(() => _sheet = sheet);
      }),
    );
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _sheet == null
        ? null
        : _PortraitPainter(
            _sheet!.image,
            MediaQuery.devicePixelRatioOf(context),
          ),
  );
}

class _PortraitPainter extends CustomPainter {
  _PortraitPainter(this.image, this.ratio);

  final ui.Image image;
  final double ratio;

  @override
  void paint(Canvas canvas, Size size) {
    for (var n = 0; n < DuoSheet.layers; n++) {
      canvas.drawImageRect(
        image,
        _source.translate(0, n * _source.height),
        Offset.zero & size,
        _brush(size, ratio),
      );
    }
  }

  @override
  bool shouldRepaint(_PortraitPainter old) =>
      old.image != image || old.ratio != ratio;
}
