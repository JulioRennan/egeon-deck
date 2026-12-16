import 'package:flutter/animation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../theme/egeon_tokens.dart';
import 'app_shortcut.dart';

/// A roda do mouse em deslize: cada degrau vira passos de quadro em quadro
/// por [EgeonMotion.wheel], com a curva [EgeonMotion.wheelCurve], e degraus
/// seguidos somam ao que falta andar.
///
/// Fica antes dos widgets (no binding) e não num `ScrollBehavior`: o
/// `Scrollable` trata a roda no próprio `Listener`, por dentro do que o
/// behavior embrulha, e o `pointerSignalResolver` entrega o evento ao mais
/// fundo. Os passos voltam pelo caminho normal, então lista, editor, terminal
/// (que soma pixels em linhas) e canvas recebem o mesmo total, picado.
///
/// O trackpad não passa por aqui: chega como pan/zoom, já liso. ⌘+roda (o
/// zoom do canvas) também não, e solta o que faltava.
class WheelSmoother {
  WheelSmoother({
    required this.dispatch,
    void Function(FrameCallback callback)? schedule,
    bool Function()? zooming,
    this.duration = EgeonMotion.wheel,
    this.curve = EgeonMotion.wheelCurve,
  }) : _schedule =
           schedule ??
           ((callback) =>
               SchedulerBinding.instance.scheduleFrameCallback(callback)),
       _zooming =
           zooming ??
           (() => isPrimaryModifierPressed(HardwareKeyboard.instance));

  /// Entrega um passo ao caminho normal dos eventos.
  final void Function(PointerEvent event) dispatch;
  final Duration duration;
  final Curve curve;
  final void Function(FrameCallback callback) _schedule;
  final bool Function() _zooming;

  /// O primeiro quadro já conta como andado: sem isso, o degrau só começaria
  /// a mover um quadro depois do salto de antes.
  static const _lead = Duration(milliseconds: 8);

  PointerScrollEvent? _last;
  Offset _total = Offset.zero;
  Offset _sent = Offset.zero;
  Duration? _start;
  var _ticking = false;

  /// Fica com [event] se for um degrau da roda; `false` deixa seguir.
  bool handle(PointerEvent event) {
    if (event is! PointerScrollEvent || event.kind != PointerDeviceKind.mouse) {
      return false;
    }
    if (_zooming()) {
      _stop();
      return false;
    }
    final last = _last;
    final rest = _total - _sent;
    // Virar a roda para o outro lado larga o que faltava, como no macOS.
    final carry =
        last != null &&
            last.device == event.device &&
            last.viewId == event.viewId &&
            _dot(rest, event.scrollDelta) > 0
        ? rest
        : Offset.zero;
    _last = event;
    _total = carry + event.scrollDelta;
    _sent = Offset.zero;
    _start = null;
    if (!_ticking) {
      _ticking = true;
      _schedule(_tick);
    }
    return true;
  }

  void _tick(Duration now) {
    final last = _last;
    if (last == null) {
      _ticking = false;
      return;
    }
    final start = _start ??= now - _lead;
    final elapsed = now - start;
    final t = duration <= Duration.zero
        ? 1.0
        : (elapsed.inMicroseconds / duration.inMicroseconds).clamp(0.0, 1.0);
    final reached = t >= 1 ? _total : _total * curve.transform(t);
    final step = reached - _sent;
    _sent = reached;
    if (t >= 1) _stop();
    if (step != Offset.zero) {
      dispatch(
        PointerScrollEvent(
          timeStamp: last.timeStamp + elapsed,
          kind: last.kind,
          device: last.device,
          position: last.position,
          scrollDelta: step,
          viewId: last.viewId,
          embedderId: last.embedderId,
        ),
      );
    }
    if (_last != null) _schedule(_tick);
  }

  void _stop() {
    _last = null;
    _total = Offset.zero;
    _sent = Offset.zero;
    _start = null;
    _ticking = false;
  }

  static double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;
}
