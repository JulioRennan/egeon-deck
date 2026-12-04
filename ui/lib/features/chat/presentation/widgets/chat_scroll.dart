import 'package:flutter/widgets.dart';

/// A rolagem da thread, numa lista invertida: o deslocamento conta a partir do
/// FIM, e o fim é o zero. Com a lista de cima para baixo o fim era a altura
/// total estimada — linhas fora da tela ainda sem medida —, a estimativa mudava
/// ao carregar o histórico e "estar no fim" virava verdade no meio da leitura,
/// e a conversa descia sozinha. Invertida, o zero é exato, o histórico antigo
/// entra lá no alto sem tirar ninguém do lugar e a conversa nasce no fim.
class ChatScroll {
  ChatScroll([ScrollController? controller])
    : controller = controller ?? ScrollController();

  final ScrollController controller;

  /// Uma descida animada em curso conta como "no fim".
  bool scrollingToBottom = false;

  /// A folga que ainda conta como o fim: um pouco acima dele é ler o que
  /// acabou de chegar.
  static const tolerance = 40.0;

  /// O fim de verdade, sem a folga.
  bool get isAtVeryBottom {
    if (!controller.hasClients) return true;
    return controller.position.pixels <= 1;
  }

  /// No fim, ou a caminho dele.
  bool get isAtBottom {
    if (scrollingToBottom) return true;
    if (!controller.hasClients) return true;
    return controller.position.pixels <= tolerance;
  }

  /// Perto do começo do que está carregado: é hora de pedir mais histórico.
  bool nearTop(double margin) {
    if (!controller.hasClients) return false;
    final position = controller.position;
    return position.pixels >= position.maxScrollExtent - margin;
  }

  /// Desce até o fim.
  void scrollToBottom({bool animated = false}) {
    if (!controller.hasClients) return;
    if (animated) {
      scrollingToBottom = true;
      controller
          .animateTo(
            0,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          )
          .whenComplete(() => scrollingToBottom = false);
      return;
    }
    scrollingToBottom = false;
    controller.jumpTo(0);
  }

  /// Pegar a thread na mão no meio da descida cancela a descida: quem parou
  /// no meio fica onde parou.
  void stopScrolling() {
    if (!scrollingToBottom || !controller.hasClients) return;
    scrollingToBottom = false;
    controller.jumpTo(controller.position.pixels);
  }

  void dispose() => controller.dispose();
}
