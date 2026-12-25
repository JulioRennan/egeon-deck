import '../../../../core/domain/repository/message_reveals.dart';

/// "Ver turno na conversa": o chat da bancada rola até a mensagem.
class ShowTurn {
  const ShowTurn(this._reveals, this.workbenchId);

  final MessageReveals _reveals;
  final String workbenchId;

  void call(String messageKey) => _reveals.ask(workbenchId, messageKey);
}
