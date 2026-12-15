import 'package:flutter/widgets.dart';

import '../../domain/entities/chat_block.dart';

/// O que o chat mostra dos arquivos que um passo tocou (decisão 94): o chip
/// clicável que abre o arquivo ao lado. Quem compõe a tela o monta, com os
/// arquivos da bancada acima; sem ele, o passo fica só com o título.
class ChatFileLinks extends InheritedWidget {
  const ChatFileLinks({
    required this.chip,
    required this.turn,
    required super.child,
    super.key,
  });

  /// O chip de [path] (absoluto) para o passo de [node]; `counts` são as
  /// linhas que o passo editou (`±`), nulo quando só leu.
  final Widget? Function(
    String node,
    String path, {
    ({int added, int removed})? counts,
  })
  chip;

  /// Os chips dos arquivos que um trecho editou, embaixo da capa:
  /// `cart.ts +3 −1`, com a legenda de como abrir.
  final Widget Function(List<GroupFile> files) turn;

  static ChatFileLinks? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ChatFileLinks>();

  @override
  bool updateShouldNotify(ChatFileLinks old) =>
      old.chip != chip || old.turn != turn;
}
