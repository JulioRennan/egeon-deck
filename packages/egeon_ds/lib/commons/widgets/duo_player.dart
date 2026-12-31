import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/pixel_motion/duo/duo_face.dart';
import '../utils/pixel_motion/duo/duo_natures.dart';
import '../utils/pixel_motion/duo/duo_rigs.dart';
import '../utils/pixel_motion/duo/duo_scene.dart';
import '../utils/pixel_motion/duo/duo_stage.dart';
import '../utils/pixel_motion/duo/duo_state_show.dart';
import '../utils/pixel_motion/duo/duo_states.dart';
import 'eg/motion_clock.dart';

/// Um rosto lido do disco: a imagem com as partes, para o retrato parado, e as
/// partes soltas, para as cenas.
class DuoSheet {
  DuoSheet._(this.image, this.face);

  final ui.Image image;
  final DuoFace face;

  static const side = DuoStage.size;

  /// Corpo, o que ele segura, olhos e boca, um embaixo do outro.
  static const layers = 4;

  static final _read = <String, DuoSheet>{};
  static final _reading = <String, Future<DuoSheet>>{};

  static DuoSheet? ready(String id) => _read[id];

  /// Fica na memória depois de lido: 135 KB por rosto.
  static Future<DuoSheet> load(String id) =>
      _reading[id] ??= _load(id).then((sheet) => _read[id] = sheet);

  static Future<DuoSheet> _load(String id) async {
    final file = await rootBundle.load('packages/egeon_ds/assets/duos/$id.png');
    final codec = await ui.instantiateImageCodec(Uint8List.sublistView(file));
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = await image.toByteData();
    const size = side * side * 4;
    Uint8List layer(int n) =>
        Uint8List.sublistView(data!, size * n, size * (n + 1));
    return DuoSheet._(
      image,
      DuoFace(
        id: id,
        body: layer(0),
        held: layer(1),
        eyes: layer(2),
        mouth: layer(3),
        rig: duoRigs[id]!,
      ),
    );
  }
}

/// O que está passando no rosto de um Duo. Um só por Duo: o do menu e o da
/// conversa mostram a mesma cena juntos. Anda enquanto alguém o vê.
class DuoPlayer {
  DuoPlayer._(this.duo, this._face, DuoState state)
    : _show = DuoStateShow(state, nature: duoNatures[_face]);

  /// O do Duo [duo]. Quem pede devolve com [release].
  factory DuoPlayer.of(
    String duo, {
    required String face,
    required DuoState state,
    bool still = false,
  }) => (_live[duo] ??= DuoPlayer._(duo, face, state))
    .._users += 1
    ..play(face, state, still: still);

  static final _live = <String, DuoPlayer>{};

  @visibleForTesting
  static int get liveCount => _live.length;

  /// O passo das cenas, em batidas inteiras do relógio do app: assim todos
  /// os Duos trocam de quadro na mesma batida, 10 vezes por segundo.
  static final step = MotionClock.step * 3;

  /// Depois de um engasgo maior que este, segue de onde está em vez de correr
  /// atrás do que perdeu.
  static const _patience = 5;

  final String duo;
  final DuoStateShow _show;
  final _stage = DuoStage();
  String _face;
  DuoScene? _scene;
  final _image = ValueNotifier<ui.Image?>(null);
  Duration _last = Duration.zero;
  int _users = 0, _viewers = 0;
  bool _drawing = false, _again = false;

  /// Com "reduzir movimento": só o quadro que resume o estado.
  bool _still = false;

  /// O quadro da vez; nulo até o rosto ser lido.
  ValueListenable<ui.Image?> get image => _image;

  @visibleForTesting
  DuoStateShow get show => _show;

  void play(String face, DuoState state, {bool still = false}) {
    final posed = still && (!_still || state.id != _show.state.id);
    _show.state = state;
    _still = still;
    if (face == _face && _scene != null) {
      if (posed) _draw();
      return;
    }
    _face = face;
    _show.nature = duoNatures[face];
    if (DuoSheet.ready(face) case final sheet?) return _wear(sheet);
    unawaited(
      DuoSheet.load(face).then(
        (sheet) {
          if (_users > 0 && _face == face) _wear(sheet);
        },
        onError: (Object error, StackTrace stack) => FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'rosto do Duo',
          ),
        ),
      ),
    );
  }

  void _wear(DuoSheet sheet) {
    _scene = DuoScene(_stage, sheet.face);
    _draw();
  }

  void release() {
    if (--_users > 0) return;
    _live.remove(duo);
    _image.value?.dispose();
    _image.dispose();
  }

  /// Alguém passou a ver o rosto; [unwatch] quando deixar. O ouvinte da imagem
  /// não serve de conta: o painel escondido continua ouvindo.
  void watch() {
    if (++_viewers > 1) return;
    MotionClock.instance.addListener(_beat);
    _last = _grid(MotionClock.instance.elapsed);
  }

  void unwatch() {
    if (--_viewers == 0) MotionClock.instance.removeListener(_beat);
  }

  void _beat() {
    if (_scene == null) return;
    final now = MotionClock.instance.elapsed;
    final due = (now - _last).inMicroseconds ~/ step.inMicroseconds;
    if (due <= 0) return;
    _last = _grid(now);
    for (var n = 0; n < (due > _patience ? 1 : due); n++) {
      _show.tick();
    }
    _draw();
  }

  /// O começo do passo em que [now] cai.
  static Duration _grid(Duration now) =>
      step * (now.inMicroseconds ~/ step.inMicroseconds);

  /// Desenha o quadro e o troca só quando a imagem nova está pronta. Se a
  /// anterior ainda não chegou, este quadro fica de fora.
  void _draw() {
    final scene = _scene;
    if (scene == null) return;
    if (_drawing) {
      // Parado não há próxima batida que o desenhe.
      _again = _still;
      return;
    }
    _drawing = true;
    final state = _show.state;
    _still ? state.paint(scene, state.entry + state.pose) : _show.paint(scene);
    // A versão síncrona só existe no Impeller; no Skia (Linux, Windows e os
    // testes) ela lança.
    ui.decodeImageFromPixels(
      Uint8List.fromList(_stage.rgba),
      DuoSheet.side,
      DuoSheet.side,
      ui.PixelFormat.rgba8888,
      (decoded) {
        _drawing = false;
        if (_users == 0) return decoded.dispose();
        final old = _image.value;
        _image.value = decoded;
        old?.dispose();
        if (_again) {
          _again = false;
          _draw();
        }
      },
    );
  }
}
