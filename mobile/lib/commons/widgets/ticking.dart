import 'dart:async';

import 'package:flutter/widgets.dart';

import '../clock_text.dart';
import '../touch_type.dart';

/// O que depende da hora: refaz-se de segundo em segundo.
class Ticking extends StatefulWidget {
  const Ticking({required this.builder, super.key});

  final Widget Function(BuildContext context, DateTime now) builder;

  @override
  State<Ticking> createState() => _TickingState();
}

class _TickingState extends State<Ticking> {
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
  Widget build(BuildContext context) =>
      widget.builder(context, TickingClock.clock());
}

/// Há quanto tempo desde [since], andando de segundo em segundo.
class TickingClock extends StatelessWidget {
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
  Widget build(BuildContext context) => Ticking(
    builder: (context, now) => Text(
      elapsedText(now.difference(since)),
      style: TouchType.mono(size, line).copyWith(color: color),
    ),
  );
}
