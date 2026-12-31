import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/menu.dart';

/// Entrega a [builder] a voz da conversa com o Duo de id `duo`.
typedef DuoVoiceBuilder = Widget Function(
  String duo,
  Widget Function(DuoVoice voice) builder,
);

/// A voz na conversa com o Duo. O ditado e o modo voz são de outras features:
/// quem monta as peças é a home, aqui só se lhes dá o lugar.
class DuoVoice {
  const DuoVoice({this.talk, this.onTalk, this.dictation});

  /// A conversa por voz com este Duo, se está aberta.
  final DuoTalking? talk;

  /// Abrir a conversa; nulo, a voz não está instalada.
  final VoidCallback? onTalk;
  final DuoDictation? dictation;
}

class DuoTalking {
  const DuoTalking({
    required this.stage,
    required this.controls,
    required this.menu,
  });

  /// A esfera, em cima do campo.
  final Widget stage;

  /// O mudo e o encerrar.
  final List<Widget> controls;

  /// As vozes e a pronúncia.
  final List<MenuItem> Function() menu;
}

enum DuoDictationPhase { ready, running, finishing, failed }

/// O ditado do campo: em que pé está, o gesto e o texto que chega.
class DuoDictation {
  const DuoDictation({
    required this.phase,
    required this.pieces,
    required this.onToggle,
    required this.button,
    this.status,
  });

  final DuoDictationPhase phase;
  final Stream<String> pieces;
  final VoidCallback onToggle;
  final Widget Function(VoidCallback onPressed) button;

  /// A linha acima do campo enquanto se dita, ou por que não deu.
  final Widget? status;

  bool get running =>
      phase == DuoDictationPhase.running ||
      phase == DuoDictationPhase.finishing;
}
