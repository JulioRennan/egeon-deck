import 'dart:async';

import 'package:flutter/widgets.dart';

/// A ampulheta de quem parou mas deixou trabalho correndo por baixo (em
/// segundo plano, aguardando vizinho), como no Swift: ⏳ e ⌛ se revezando.
/// Vira devagar de propósito: não é o agente trabalhando na sua frente, e
/// girar no ritmo do spinner diria o contrário. O quadro sai do relógio, então
/// todas as ampulhetas da tela viram juntas.
class Hourglass extends StatefulWidget {
  const Hourglass({this.size = 12, super.key});

  final double size;

  static const turn = Duration(milliseconds: 600);

  /// O quadro de agora: o mesmo para todas, em qualquer lugar da tela.
  static String glyphAt(DateTime now) =>
      (now.millisecondsSinceEpoch ~/ turn.inMilliseconds).isEven ? '⏳' : '⌛';

  @override
  State<Hourglass> createState() => _HourglassState();
}

class _HourglassState extends State<Hourglass> {
  Timer? _timer;
  late String _glyph = Hourglass.glyphAt(DateTime.now());

  var _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    _timer?.cancel();
    _timer = null;
    if (!_still) _schedule();
  }

  /// Acorda só na próxima virada do relógio, não a cada tanto para conferir.
  void _schedule() {
    final turn = Hourglass.turn.inMilliseconds;
    final now = DateTime.now().millisecondsSinceEpoch;
    _timer = Timer(Duration(milliseconds: turn - now % turn), _tick);
  }

  void _tick() {
    if (!mounted || _still) return;
    setState(() => _glyph = Hourglass.glyphAt(DateTime.now()));
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox(
      width: widget.size,
      height: widget.size,
      // O estado já tem nome em quem a usa (o StatusDot): o emoji não fala de novo.
      child: ExcludeSemantics(
        child: Center(
          child: Text(
            _glyph,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: widget.size * 0.85,
              height: 1,
              decoration: TextDecoration.none,
            ),
          ),
        ),
      ),
    ),
  );
}
