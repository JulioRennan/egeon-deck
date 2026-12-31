/// A hora de [at] no relógio deste celular: "20:19".
String clockText(DateTime at) {
  final local = at.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

/// Há quanto tempo, como o design conta a espera: "00:56", "1:04:12".
String elapsedText(Duration spent) {
  final all = spent.isNegative ? 0 : spent.inSeconds;
  final hours = all ~/ 3600;
  final rest = '${_two(all ~/ 60 % 60)}:${_two(all % 60)}';
  return hours > 0 ? '$hours:$rest' : rest;
}

String _two(int n) => n.toString().padLeft(2, '0');
