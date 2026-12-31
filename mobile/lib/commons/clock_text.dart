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

/// Há quanto tempo, numa medida só: "há 12 s", "há 3 min", "há 2 dias". O
/// relógio do computador pode estar adiantado: até um segundo é "agora".
String agoText(Duration spent) => switch (spent) {
  Duration(inSeconds: < 1) => 'agora',
  Duration(inMinutes: < 1, :final inSeconds) => 'há $inSeconds s',
  Duration(inHours: < 1, :final inMinutes) => 'há $inMinutes min',
  Duration(inDays: < 1, :final inHours) => 'há $inHours h',
  Duration(inDays: 1) => 'há 1 dia',
  Duration(:final inDays) => 'há $inDays dias',
};

String _two(int n) => n.toString().padLeft(2, '0');
