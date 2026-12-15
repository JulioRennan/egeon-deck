import 'package:flutter/widgets.dart';

import '../../../../core/domain/entities/file_quote.dart';

/// O que o editor pede a quem o mostra (o canvas, o chat, a tela inteira):
/// citar no composer, mandar a um agente e abrir o turno na conversa. Nulo
/// esconde o botão.
class FilesActions extends InheritedWidget {
  const FilesActions({
    required super.child,
    this.onQuote,
    this.onSendTo,
    this.defaultAgent,
    this.onShowTurn,
    super.key,
  });

  /// "Citar no composer": o chip no composer da conversa aberta.
  final void Function(FileQuote quote)? onQuote;

  /// "Mandar para" um agente: abre a conversa dele com o chip no composer.
  final void Function(String node, FileQuote quote)? onSendTo;

  /// O agente da conversa aberta, quando as linhas não são de ninguém.
  final String? defaultAgent;

  /// "Ver turno na conversa": a chave da mensagem no chat.
  final void Function(String node, String message)? onShowTurn;

  static FilesActions? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FilesActions>();

  @override
  bool updateShouldNotify(FilesActions old) =>
      old.onQuote != onQuote ||
      old.onSendTo != onSendTo ||
      old.defaultAgent != defaultAgent ||
      old.onShowTurn != onShowTurn;
}
