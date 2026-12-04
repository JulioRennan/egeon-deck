part of 'chat_attachments_cubit.dart';

/// Os arquivos que vão com a próxima mensagem.
sealed class ChatAttachmentsState {
  const ChatAttachmentsState(this.paths);

  final List<String> paths;
}

/// Nada anexado: o composer é só o campo.
final class AttachmentsNone extends ChatAttachmentsState {
  const AttachmentsNone() : super(const []);
}

/// Arquivos esperando o enviar, na ordem em que foram soltos.
final class AttachmentsReady extends ChatAttachmentsState {
  const AttachmentsReady(super.paths);
}
