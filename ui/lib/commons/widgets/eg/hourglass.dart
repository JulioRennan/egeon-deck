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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _timer?.cancel();
      _timer = null;
    } else {
      _timer ??= Timer.periodic(Hourglass.turn ~/ 6, (_) => _tick());
    }
  }

  void _tick() {
    final glyph = Hourglass.glyphAt(DateTime.now());
    if (glyph != _glyph && mounted) setState(() => _glyph = glyph);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    width: widget.size,
    height: widget.size,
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
  );
}
