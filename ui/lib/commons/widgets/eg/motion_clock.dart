import 'dart:async';

import 'package:flutter/animation.dart';
import 'package:flutter/foundation.dart';

/// O relógio das animações que não param (spinner, pulso): um só para o app,
/// batendo [step] — 30 quadros por segundo — e só enquanto alguém o ouve.
///
/// Um `AnimationController` por spinner pedia um quadro novo a cada vsync, de
/// 60 a 120 por segundo, para sempre: medido, um ponto pulsando levava a UI de
/// 4% para 21% de CPU, e no Linux a GPU a 99%. Batendo junto, dez spinners
/// pedem 30 quadros por segundo, não dez vezes mais. A 10 por segundo o
/// spinner pulava 40° por quadro e parecia travado.
class MotionClock extends ChangeNotifier {
  MotionClock._();

  static final instance = MotionClock._();

  static const step = Duration(microseconds: 33333);

  Timer? _timer;
  var _elapsed = Duration.zero;

  /// Há quanto tempo bate, para o que começa num instante e acaba noutro.
  Duration get elapsed => _elapsed;

  /// Onde está, de 0 a 1, um ciclo de [period]: todos no mesmo passo.
  double phase(Duration period) =>
      (_elapsed.inMicroseconds % period.inMicroseconds) / period.inMicroseconds;

  /// O ciclo de [period] como `Animation`, para `RotationTransition` e afins.
  /// O mesmo objeto para o mesmo período: com um novo a cada build, o widget
  /// trocava de ouvinte, o relógio parava e recomeçava do zero, e o spinner
  /// reconstruído em rajada congelava.
  static Animation<double> cycle(Duration period) =>
      _cycles.putIfAbsent(period, () => _Cycle(period));

  static final _cycles = <Duration, _Cycle>{};

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    // Pelo `tick`, que conta também as batidas perdidas: com a UI ocupada o
    // timer atrasa, e somando um passo por batida o spinner desacelerava.
    _timer ??= Timer.periodic(step, (timer) {
      _elapsed = step * timer.tick;
      notifyListeners();
      // Quem sai de dentro da própria batida só deixa a lista depois dela: o
      // `removeListener` ainda o contava, e o relógio batia para ninguém.
      _restIfAlone();
    });
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    _restIfAlone();
  }

  void _restIfAlone() {
    if (hasListeners) return;
    // Ninguém animando: o relógio para e recomeça do zero na próxima vez.
    _timer?.cancel();
    _timer = null;
    _elapsed = Duration.zero;
  }
}

class _Cycle extends Animation<double> {
  _Cycle(this.period);

  final Duration period;

  @override
  void addListener(VoidCallback listener) =>
      MotionClock.instance.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      MotionClock.instance.removeListener(listener);

  @override
  void addStatusListener(AnimationStatusListener listener) {}

  @override
  void removeStatusListener(AnimationStatusListener listener) {}

  @override
  AnimationStatus get status => AnimationStatus.forward;

  @override
  double get value => MotionClock.instance.phase(period);
}
