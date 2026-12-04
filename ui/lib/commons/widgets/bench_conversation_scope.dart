import 'package:flutter/widgets.dart';

/// A ponte entre o chat e a linha da bancada na coluna (decisão 65): no chat a
/// própria bancada é a conversa geral, então a linha dela abre essa conversa e
/// fica marcada quando ela está aberta. Quem publica é o chat, que sabe a sala
/// aberta; quem lê é a linha da bancada, que mora na barra lateral.
class BenchConversationScope extends InheritedWidget {
  const BenchConversationScope({
    required this.benchOpen,
    required this.openBench,
    required super.child,
    super.key,
  });

  /// A conversa da bancada (a geral) está na tela.
  final bool benchOpen;

  /// Abre a conversa da bancada.
  final VoidCallback openBench;

  static BenchConversationScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BenchConversationScope>();

  @override
  bool updateShouldNotify(BenchConversationScope old) =>
      old.benchOpen != benchOpen || old.openBench != openBench;
}
