import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../card/presentation/widgets/card_motion.dart';

/// Quando a tela do terminal se redesenha (decisão 57). O buffer recebe todo
/// quadro do core; isto só decide quando a grade e o cursor vão à tela: a
/// cada mudança, no máximo a cada [slowStep], ou só quando voltar à vista.
class TerminalRepaint extends ChangeNotifier {
  TerminalRepaint([this._pace = BodyPace.live]);

  /// Quatro por segundo: com o texto miúdo do zoom afastado, ainda se vê
  /// que o agente está escrevendo.
  static const slowStep = Duration(milliseconds: 250);

  BodyPace _pace;
  var _stale = false;
  Timer? _timer;

  BodyPace get pace => _pace;

  set pace(BodyPace value) {
    if (value == _pace) return;
    _pace = value;
    _timer?.cancel();
    _timer = null;
    // Voltou à vista (ou ao zoom legível) com mudança guardada: mostra já.
    if (value != BodyPace.frozen) _flush();
  }

  /// Chegou quadro novo.
  void changed() {
    _stale = true;
    switch (_pace) {
      case BodyPace.live:
        _flush();
      case BodyPace.slow:
        _timer ??= Timer(slowStep, _flush);
      case BodyPace.frozen:
        break;
    }
  }

  void _flush() {
    _timer = null;
    if (!_stale) return;
    _stale = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
