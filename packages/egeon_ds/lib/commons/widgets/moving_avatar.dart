import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../utils/agent_avatar.dart';
import '../utils/pixel_motion/avatar_rigs.dart';
import '../utils/pixel_motion/pixel_clip.dart';
import '../utils/pixel_motion/pixel_sprite.dart';
import 'agent_avatar.dart';
import 'eg/motion_clock.dart';
import 'eg/status.dart';

/// `--dart-define=EGEON_AVATAR_MOTION=false` deixa todos os retratos parados.
const avatarMotion = bool.fromEnvironment(
  'EGEON_AVATAR_MOTION',
  defaultValue: true,
);

/// O retrato que se mexe conforme o estado do agente (decisão 127): os quadros
/// saem do mesmo PNG do [AgentAvatar], por código.
class MovingAvatar extends StatefulWidget {
  const MovingAvatar(
    this.sprite, {
    required this.status,
    required this.tint,
    this.size = 40,
    this.replay = false,
    super.key,
  });

  final String sprite;
  final Status status;

  /// A cor do estado: a das faíscas, do "!" e do "z".
  final Color tint;
  final double size;

  /// Toca ao aparecer também o que toca uma vez só. Sem isto, abrir a bancada
  /// com um agente que já terminou mostra o fim, não a festa de novo.
  final bool replay;

  @override
  State<MovingAvatar> createState() => _MovingAvatarState();
}

class _MovingAvatarState extends State<MovingAvatar> {
  final _frame = ValueNotifier(0);
  MovingAvatarSheet? _sheet;
  MovingAvatarSheet? _loading;
  Duration? _start;

  /// Se o próximo clipe a entrar é notícia: o de uma vez toca, em vez de já
  /// aparecer no fim.
  late bool _playNext = widget.replay;

  /// O clipe de uma vez que está na tela já acabou: fica no fim, ou no descanso.
  /// É dele, não do que está
  /// carregando: senão um fim durante a carga cortava o seguinte.
  var _ended = false;
  var _still = false;
  var _visible = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    _visible = TickerMode.valuesOf(context).enabled;
    _sync();
  }

  @override
  void didUpdateWidget(MovingAvatar old) {
    super.didUpdateWidget(old);
    final changed = old.status != widget.status;
    if (!changed && old.sprite == widget.sprite && old.tint == widget.tint) {
      return;
    }
    // Trocar só o retrato ou a cor não é notícia: não repete a festa.
    if (changed) _playNext = true;
    _load();
  }

  void _load() {
    _loading?.release();
    final sheet = _loading = MovingAvatarSheet.of(
      widget.sprite,
      widget.status,
      widget.tint,
    );
    if (sheet.image != null) return _show(sheet);
    unawaited(
      sheet.ready.then((_) {
        // Outro card igual mantém a folha viva depois que este sai da tela.
        if (mounted && _loading == sheet) setState(() => _show(sheet));
      }),
    );
  }

  /// O clipe antigo fica na tela até aqui: a troca não pisca.
  void _show(MovingAvatarSheet sheet) {
    _stop();
    _sheet?.release();
    _loading = null;
    _sheet = sheet;
    _ended = !sheet.clip.loops && !_playNext;
    _playNext = false;
    // O índice da folha antiga pode nem existir na nova.
    _frame.value = sheet.frameOf[0];
    _sync();
  }

  void _sync() {
    final sheet = _sheet;
    if (sheet == null) return;
    final clip = sheet.clip;
    // Interrompida no meio, a festa acabou: ao voltar não recomeça.
    if (!clip.loops && (_still || (!_visible && _start != null))) {
      _ended = true;
    }
    if (_still) {
      _stop();
      _frame.value = sheet.frameOf[clip.still];
    } else if (_ended && clip.restFrom == null) {
      _stop();
      _frame.value = sheet.frameOf[clip.last];
    } else if (!_visible) {
      _stop();
    } else if (_start == null) {
      MotionClock.instance.addListener(_tick);
      // Começa na grade do passo, não no instante em que apareceu: assim os
      // cards trocam de pose na mesma batida. Cada um na sua, dez agentes
      // parados pediam 30 quadros por segundo; juntos, uns 3.
      final now = MotionClock.instance.elapsed.inMicroseconds;
      final grid = clip.restFrom == null ? clip.step : breathStep;
      _start = Duration(
        microseconds:
            now -
            now % grid.inMicroseconds -
            _ahead(clip) * clip.step.inMicroseconds,
      );
      _frame.value =
          sheet.frameOf[clip.indexAt(MotionClock.instance.elapsed - _start!)];
    }
  }

  /// Quantas poses este retrato está à frente: respirando todos juntos,
  /// pareciam um só. Inteiras, para a troca seguir na batida comum.
  int _ahead(PixelClip clip) {
    final own = widget.sprite.codeUnits.fold(0, (a, b) => a * 31 + b);
    if (clip.restFrom case final rest?) {
      if (!_ended) return 0;
      return rest + own % ((clip.poses.length - rest) ~/ 2) * 2;
    }
    final calm = clip.step == breathStep;
    return calm && clip.loops ? own % clip.poses.length : 0;
  }

  void _tick() {
    final elapsed = MotionClock.instance.elapsed - _start!;
    final sheet = _sheet!;
    _frame.value = sheet.frameOf[sheet.clip.indexAt(elapsed)];
    if (!_ended && sheet.clip.endedAt(elapsed)) {
      _ended = true;
      if (sheet.clip.restFrom == null) _stop();
    }
  }

  void _stop() {
    if (_start == null) return;
    _start = null;
    MotionClock.instance.removeListener(_tick);
  }

  @override
  void dispose() {
    _stop();
    _loading?.release();
    _sheet?.release();
    _frame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _sheet?.image;
    if (image == null) return AgentAvatar(widget.sprite, size: widget.size);
    return Semantics(
      image: true,
      label: agentAvatars[widget.sprite],
      // Camada própria: a cada pose só o retrato repinta, não o card.
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _FramePainter(image, _frame),
        ),
      ),
    );
  }
}

class _FramePainter extends CustomPainter {
  _FramePainter(this.image, this.frame) : super(repaint: frame);

  final ui.Image image;
  final ValueNotifier<int> frame;

  static const _side = PixelSprite.size + 0.0;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    image,
    Rect.fromLTWH(0, frame.value * MovingAvatarSheet.stride, _side, _side),
    Offset.zero & size,
    // O mesmo filtro do AgentAvatar: parado, os dois têm de ser iguais.
    Paint()..filterQuality = FilterQuality.medium,
  );

  @override
  bool shouldRepaint(_FramePainter old) => old.image != image;
}

/// Os quadros de um retrato num estado, numa imagem só, um embaixo do outro.
/// Dois cards iguais repartem a mesma; sai da memória com o último.
class MovingAvatarSheet {
  MovingAvatarSheet._(this._key, this.clip);

  factory MovingAvatarSheet.of(String sprite, Status status, Color tint) {
    final key = (sprite, status, tint.toARGB32());
    if (_live[key] case final sheet?) return sheet.._users += 1;
    // Conta quem pediu antes de desenhar: sem ninguém usando, o desenho para.
    final sheet = _live[key] = MovingAvatarSheet._(
      key,
      clipOf(status, avatarRigs[sprite] ?? const SpriteRig()),
    ).._users = 1;
    // Falhou ao ler ou desenhar: `ready` nunca completa e fica o que está na
    // tela. O erro vai para o log do Flutter.
    unawaited(
      sheet._bake().onError<Object>(
        (error, stack) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'retratos animados',
          ),
        ),
      ),
    );
    return sheet;
  }

  /// O vão transparente entre dois quadros: reduzindo, o filtro lê além da
  /// borda, e sem ele os pés de um quadro viram um risco na cabeça do seguinte.
  static const _gap = 8;

  /// Do topo de um quadro ao do seguinte.
  static const stride = PixelSprite.size + _gap + 0.0;

  static final _live = <(String, Status, int), MovingAvatarSheet>{};

  /// Quantas estão na memória.
  @visibleForTesting
  static int get liveCount => _live.length;

  /// Os pixels de cada PNG já lido. Não esvazia: 64 KB por retrato, 3,5 MB com
  /// os 56.
  static final _sprites = <String, PixelSprite>{};

  final (String, Status, int) _key;
  final PixelClip clip;
  final _ready = Completer<void>();
  var _users = 0;

  late final List<int> frameOf;
  ui.Image? image;

  /// Não completa se todos saíram antes de ficar pronta.
  Future<void> get ready => _ready.future;

  Future<void> _bake() async {
    final (name, _, tint) = _key;
    final sprite = _sprites[name] ??= await _read(name);
    if (_users == 0) return;
    // Uns 10 ms por clipe, até 50 nos mais longos: na UI, engasgava a tela.
    final baked = await _bakeAside(sprite, clip, tint);
    if (_users == 0) return;
    final bytes = BytesBuilder(copy: false);
    final gap = Uint8List(PixelSprite.size * _gap * 4);
    for (final frame in baked.frames) {
      bytes
        ..add(frame)
        ..add(gap);
    }
    frameOf = baked.frameOf;
    // A versão síncrona só existe no Impeller; no Skia (Linux, Windows e os
    // testes) ela lança.
    ui.decodeImageFromPixels(
      bytes.takeBytes(),
      PixelSprite.size,
      stride.toInt() * baked.frames.length,
      ui.PixelFormat.rgba8888,
      (decoded) {
        if (_users == 0) return decoded.dispose();
        image = decoded;
        _ready.complete();
      },
    );
  }

  /// Fora do método de instância para a mensagem não levar a folha junto.
  static Future<BakedPixels> _bakeAside(
    PixelSprite sprite,
    PixelClip clip,
    int tint,
  ) => Isolate.run(() => bakeClip(sprite, clip, tint));

  static Future<PixelSprite> _read(String name) async {
    final file = await rootBundle.load(
      'packages/egeon_ds/assets/avatars/$name.png',
    );
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(file));
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final pixels = await image.toByteData();
    image.dispose();
    return PixelSprite(
      Uint8List.sublistView(pixels!),
      rig: avatarRigs[name] ?? const SpriteRig(),
    );
  }

  void release() {
    if (--_users > 0) return;
    _live.remove(_key);
    image?.dispose();
    image = null;
  }
}
