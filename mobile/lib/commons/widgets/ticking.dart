import 'dart:async';

import 'package:flutter/widgets.dart';

import '../clock_text.dart';
import '../touch_type.dart';

/// Há quanto tempo desde [since], andando de segundo em segundo.
class TickingClock extends StatefulWidget {
  const TickingClock(
    this.since, {
    required this.color,
    this.size = 13,
    this.line = 22,
    super.key,
  });

  final DateTime since;
  final Color color;
  final double size;
  final double line;

  /// A hora de todos os relógios; o teste a troca.
  static DateTime Function() clock = DateTime.now;

  @override
  State<TickingClock> createState() => _TickingClockState();
}

class _TickingClockState extends State<TickingClock> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    elapsedText(TickingClock.clock().difference(widget.since)),
    style: TouchType.mono(
      widget.size,
      widget.line,
    ).copyWith(color: widget.color),
  );
}
