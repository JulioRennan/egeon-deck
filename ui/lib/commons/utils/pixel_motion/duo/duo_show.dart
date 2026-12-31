import 'dart:math';
import 'dart:typed_data';

import 'duo_scene.dart';
import 'duo_stage.dart';
import 'duo_tale.dart';
import 'duo_tales.dart';

/// Um quadro do que está passando: a história, onde ela está, quanto o corpo já
/// andou e, quando a mania interrompe, onde a mania está.
typedef _Shot = (DuoTale? tale, int frame, int beat, DuoQuirk? quirk, int i);

/// Quem decide o que passa: sorteia uma história da tarefa sem repetir até
/// passarem todas, deixa ele só respirar entre uma e outra e, quando a tarefa
/// muda, desfaz a cena em vez de cortar seco. O jeito do bicho entra aqui: a
/// história que é só dele nos estados longos, a mania no meio das outras.
class DuoShow {
  DuoShow(this._task, {this._nature, int? seed}) : _dice = Random(seed) {
    _breathe();
  }

  /// Uma respiração inteira. A pausa conta em respirações para ele estar na
  /// pose do retrato na hora em que a história começa.
  static const breath = 32;
  static const _fade = 6;

  /// De cada dez histórias comuns, em quantas a mania escapa.
  static const _often = 6;

  final Random _dice;
  final _left = <DuoTale>[];
  DuoTask _task;
  DuoNature? _nature;
  DuoTale? _tale, _last;
  int _frame = 0, _long = 0;

  /// Quanto a respiração andou com a história parada na mania. Continua depois
  /// dela: voltando ao quadro de antes, o que balança dava um pulo.
  int _ahead = 0;
  bool _met = false;

  /// O quadro em que a história vai parar para a mania, e onde a mania está.
  int? _pause, _quirk;
  _Shot? _leaving;
  int _faded = 0;

  DuoTask get task => _task;

  /// A história que está passando; nula enquanto ele só respira.
  DuoTale? get tale => _tale;
  int get frame => _frame;

  /// A mania que interrompeu a história, se houver.
  DuoQuirk? get quirk => _quirk == null ? null : _nature?.quirk;

  set task(DuoTask value) {
    if (value.id == _task.id) return;
    _leave();
    _task = value;
    _left.clear();
    _begin();
  }

  /// Trocar de bicho no meio da história que é só do outro troca a história.
  set nature(DuoNature? value) {
    if (identical(value, _nature)) return;
    final own = _nature?.tales.contains(_tale) ?? false;
    if (own || _quirk != null) _leave();
    _quirk = _pause = null;
    _nature = value;
    _met = false;
    _left.clear();
    if (own) _begin();
  }

  void tick() {
    if (_leaving != null && ++_faded >= _fade) _leaving = null;
    if (_quirk case final beat?) {
      _quirk = beat + 1 < DuoQuirk.frames ? beat + 1 : null;
      if (_quirk == null) _ahead += DuoQuirk.frames;
      return;
    }
    if (_frame == _pause) {
      _pause = null;
      _quirk = 0;
      return;
    }
    if (++_frame < _long) return;
    _tale == null ? _begin() : _breathe();
  }

  void paint(DuoScene k) {
    final leaving = _leaving;
    if (leaving == null) return _draw(k, _shot);
    _draw(k, leaving);
    final old = Uint8List.fromList(k.stage.rgba);
    _draw(k, _shot);
    // Ponto a ponto, cada um na sua vez: some sem piscar.
    final gone = (_faded + 1) / (_fade + 1);
    for (var p = 0; p < DuoStage.size * DuoStage.size; p++) {
      if (duoNoise(p, 3) >= gone) {
        k.stage.rgba.setRange(p * 4, p * 4 + 4, old, p * 4);
      }
    }
  }

  _Shot get _shot => (_tale, _frame, _frame + _ahead, quirk, _quirk ?? 0);

  void _leave() {
    _leaving = _shot;
    _faded = 0;
    _quirk = _pause = null;
  }

  void _draw(DuoScene k, _Shot shot) {
    final (tale, frame, beat, quirk, i) = shot;
    if (tale != null) {
      return quirk == null
          ? tale.paint(k, frame, beat: beat)
          : quirk.paint(k, tale, frame, i);
    }
    k
      ..frame = frame
      ..sink = 0
      ..stage.clear()
      ..me(held: 1);
  }

  void _begin() {
    final own = _task.long
        ? _nature?.tales ?? const <DuoTale>[]
        : const <DuoTale>[];
    if (_left.isEmpty) {
      _left.addAll([..._task.tales, ...own]..shuffle(_dice));
      if (_left.length > 1 && _left.last == _last) {
        _left.insert(0, _left.removeLast());
      }
      // Na primeira vez ele se apresenta com a que é só dele.
      if (own.isNotEmpty && !_met) {
        _met = true;
        _left
          ..remove(own.first)
          ..add(own.first);
      }
    }
    final tale = _last = _tale = _left.removeLast();
    _frame = _ahead = 0;
    _long = tale.frames;
    final calm = duoCalm[tale.id];
    _pause = _nature != null && calm != null && _dice.nextInt(10) < _often
        ? calm[_dice.nextInt(calm.length)]
        : null;
  }

  void _breathe() {
    final (least, most) = _task.rest;
    _tale = null;
    _frame = _ahead = 0;
    _long = breath * (least + _dice.nextInt(most - least + 1));
  }
}
