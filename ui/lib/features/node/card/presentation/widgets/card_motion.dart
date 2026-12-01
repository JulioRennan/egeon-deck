import 'package:flutter/widgets.dart';

/// Quanto o corpo de um card deve se redesenhar (decisão 57).
enum BodyPace {
  /// À vista e legível: a cada mudança.
  live,

  /// Zoom afastado, onde o texto mal se lê: poucas vezes por segundo.
  slow,

  /// Fora da vista: não redesenha; ao voltar, mostra o estado de agora.
  frozen,
}

/// O que o canvas diz ao corpo de um card sobre o movimento: um corpo nativo
/// (a página web) só pode viver na tela quando o canvas está parado e sem zoom;
/// senão mostra a última captura, que acompanha a transformação.
class CardMotion extends InheritedWidget {
  const CardMotion({
    required this.live,
    this.pace = BodyPace.live,
    required super.child,
    super.key,
  });

  /// Zoom em 100% e canvas parado.
  final bool live;

  /// O ritmo de redesenho do corpo, pela vista e pelo zoom.
  final BodyPace pace;

  /// Sem canvas por perto (um card solto), vale ao vivo.
  static bool liveOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CardMotion>()?.live ?? true;

  static BodyPace paceOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CardMotion>()?.pace ??
      BodyPace.live;

  @override
  bool updateShouldNotify(CardMotion old) =>
      old.live != live || old.pace != pace;
}
