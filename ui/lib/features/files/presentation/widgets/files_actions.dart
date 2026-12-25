import 'package:flutter/widgets.dart';

/// O que o editor pede a quem o mostra: falar com um agente e abrir o
/// turno na conversa. Nulo
/// esconde o botão.
class FilesActions extends InheritedWidget {
  const FilesActions({
    required super.child,
    this.onTalkTo,
    this.onShowTurn,
    super.key,
  });

  /// O clique na marca de um pedido: abre a conversa com o agente dele.
  final ValueChanged<String>? onTalkTo;

  /// "Ver turno na conversa": a chave da mensagem no chat.
  final void Function(String message)? onShowTurn;

  static FilesActions? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FilesActions>();

  @override
  bool updateShouldNotify(FilesActions old) =>
      old.onTalkTo != onTalkTo || old.onShowTurn != onShowTurn;
}
