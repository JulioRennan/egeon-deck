import 'dart:typed_data';

import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_states.dart';
import 'duo_tale.dart';

/// Quem decide o que passa no rosto: a cena do estado, sempre a mesma, do
/// começo ao fim dele. Estado repetido não recomeça nada; o novo desfaz a cena
/// de antes e entra com a dele. O jeito do bicho tem hora marcada: a mania no
/// mesmo ponto da volta e, parado há um tempo, a história que é só dele.
class DuoStateShow {
  DuoStateShow(this._state, {this._nature});

  static const _fade = 6;

  /// De quantas em quantas voltas a mania aparece, e a história dele.
  static const habit = 2, hobby = 6;

  DuoState _state;
  DuoNature? _nature;

  /// [_frame] conta desde que o estado começou; [_ahead] é quanto a respiração
  /// andou com a cena parada na mania.
  int _frame = 0, _ahead = 0;
  int? _quirk, _own;
  void Function(DuoScene k)? _leaving;
  int _faded = 0;

  DuoState get state => _state;
  int get frame => _frame;

  /// A mania em andamento, se houver.
  DuoQuirk? get quirk => _quirk == null ? null : _nature?.quirk;

  /// A história dele em andamento, se houver.
  DuoTale? get tale => _own == null ? null : _nature?.tales.first;

  set state(DuoState value) {
    if (value.id == _state.id) return;
    _leave();
    _state = value;
    _frame = _ahead = 0;
  }

  set nature(DuoNature? value) {
    if (identical(value, _nature)) return;
    if (_quirk != null || _own != null) _leave();
    _nature = value;
  }

  void tick() {
    if (_leaving != null && ++_faded >= _fade) _leaving = null;
    if (_quirk case final i?) {
      _quirk = i + 1 < DuoQuirk.frames ? i + 1 : null;
      if (_quirk == null) _ahead += DuoQuirk.frames;
      return;
    }
    if (_own case final i?) {
      _own = i + 1 < _nature!.tales.first.frames ? i + 1 : null;
      return;
    }
    _frame++;
    final at = _frame - _state.entry;
    if (at < _state.turn || _nature == null) return;
    final round = at ~/ _state.turn;
    if (at % _state.turn == _state.habit && round % habit == 1) _quirk = 0;
    if (_state.hobby && at % _state.turn == 0 && round % hobby == 0) _own = 0;
  }

  void paint(DuoScene k) {
    final leaving = _leaving;
    if (leaving == null) return _now(k);
    leaving(k);
    final old = Uint8List.fromList(k.stage.rgba);
    _now(k);
    // Ponto a ponto, cada um na sua vez: some sem piscar.
    final gone = (_faded + 1) / (_fade + 1);
    for (var p = 0; p < DuoStage.size * DuoStage.size; p++) {
      if (duoNoise(p, 3) >= gone) {
        k.stage.rgba.setRange(p * 4, p * 4 + 4, old, p * 4);
      }
    }
  }

  void Function(DuoScene k) get _now {
    final (state, frame, beat) = (_state, _frame, _frame + _ahead);
    if (_quirk case final i?) {
      final quirk = _nature!.quirk;
      return (k) =>
          quirk.over(k, i, () => state.paint(k, frame, beat: beat + i));
    }
    if (_own case final i?) {
      final tale = _nature!.tales.first;
      return (k) => tale.paint(k, i);
    }
    return (k) => state.paint(k, frame, beat: beat);
  }

  void _leave() {
    _leaving = _now;
    _faded = 0;
    _quirk = _own = null;
  }
}
