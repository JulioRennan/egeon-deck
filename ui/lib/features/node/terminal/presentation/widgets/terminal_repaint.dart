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

  // Um relógio para todos os terminais lentos: cada um com o seu, fora de
  // fase, 20 terminais pediam quadro a toda hora (medido: ~40 por segundo).
  static final _due = <TerminalRepaint>{};
  static Timer? _clock;

  static void _tick() {
    _clock = null;
    final due = [..._due];
    _due.clear();
    for (final repaint in due) {
      repaint._flush();
    }
  }

  BodyPace _pace;
  var _stale = false;

  BodyPace get pace => _pace;

  set pace(BodyPace value) {
    if (value == _pace) return;
    _pace = value;
    _leaveClock();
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
        _due.add(this);
        _clock ??= Timer(slowStep, _tick);
      case BodyPace.frozen:
        break;
    }
  }

  void _flush() {
    if (!_stale) return;
    _stale = false;
    notifyListeners();
  }

  void _leaveClock() {
    _due.remove(this);
    if (_due.isEmpty) {
      _clock?.cancel();
      _clock = null;
    }
  }

  @override
  void dispose() {
    _leaveClock();
    super.dispose();
  }
}
