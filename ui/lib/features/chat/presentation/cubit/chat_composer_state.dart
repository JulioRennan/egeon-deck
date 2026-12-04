part of 'chat_composer_cubit.dart';

/// Para quem o composer manda e o que ele cita.
sealed class ChatComposerState {
  const ChatComposerState({this.target, this.quote, this.room});

  /// O destino: quem está em foco, se vive; senão o primeiro agente vivo.
  final ChatParticipantInfo? target;

  /// A linha que o composer está citando, se houver.
  final ChatBlock? quote;

  /// A conversa aberta: `null` é a Geral, a da bancada inteira.
  final String? room;
}

/// Ninguém vivo na conversa: não há para quem mandar.
final class ComposerNobody extends ChatComposerState {
  const ComposerNobody({super.room});
}

/// Para um agente: a thread fica na tela.
final class ComposerToAgent extends ChatComposerState {
  const ComposerToAgent(ChatParticipantInfo agent, {super.quote, super.room})
    : super(target: agent);
}

/// Para um shell: clicar nele é querer VER o terminal, que entra no lugar da
/// thread (se já tem tela). Enter manda comando para ele; se o shell morre, o
/// foco cai num agente e a thread volta.
final class ComposerToShell extends ChatComposerState {
  const ComposerToShell(ChatParticipantInfo shell, {super.quote, super.room})
    : super(target: shell);
}

/// Para todos os agentes vivos da Geral: cada um responde com o próprio
/// modelo.
final class ComposerToAll extends ChatComposerState {
  const ComposerToAll(this.agents, {super.quote});

  final List<ChatParticipantInfo> agents;
}
