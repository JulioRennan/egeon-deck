part of 'chat_voice_cubit.dart';

/// A mão no botão de falar e o último passo da voz de cada agente.
sealed class ChatVoiceState {
  const ChatVoiceState([this.heard = const {}]);

  final Map<String, VoiceOfAgent> heard;

  VoiceOfAgent of(String agent) => heard[agent] ?? VoiceReady(agent);
}

final class VoiceHandFree extends ChatVoiceState {
  const VoiceHandFree([super.heard]);
}

/// O botão de [agent] está apertado.
final class VoiceHandHolding extends ChatVoiceState {
  const VoiceHandHolding(this.agent, [super.heard]);

  final String agent;

  /// Apertado e sem notícia do core, ainda se prepara.
  @override
  VoiceOfAgent of(String agent) =>
      heard[agent] ??
      (agent == this.agent ? VoicePreparing(agent) : VoiceReady(agent));
}

/// O que o botão de falar mostra.
sealed class ComposerVoice {
  const ComposerVoice();
}

/// O destino não tem voz: sem botão.
final class VoiceHidden extends ComposerVoice {
  const VoiceHidden();
}

/// Para todos, com quem tenha voz na conversa: falta escolher um.
final class VoiceUnaddressed extends ComposerVoice {
  const VoiceUnaddressed();
}

/// A voz de um agente: [agent] é o id dele.
sealed class VoiceOfAgent extends ComposerVoice {
  const VoiceOfAgent(this.agent);

  final String agent;
}

final class VoiceReady extends VoiceOfAgent {
  const VoiceReady(super.agent);
}

/// Apertado, e o CLI ainda não ouve: o que se disser agora se perde.
final class VoicePreparing extends VoiceOfAgent {
  const VoicePreparing(super.agent, {this.enabling = false, this.notice = ''});

  /// Ainda ligando o modo de voz do CLI.
  final bool enabling;

  /// O que o core avisa ao ligar: a mudança vale fora do app.
  final String notice;
}

final class VoiceRecording extends VoiceOfAgent {
  const VoiceRecording(super.agent, this.since);

  final DateTime since;
}

final class VoiceTranscribing extends VoiceOfAgent {
  const VoiceTranscribing(super.agent);
}

/// Acabou sem mandar nada, e o core diz o porquê (a voz acabou de ser
/// ligada, por exemplo). Não é erro.
final class VoiceHint extends VoiceOfAgent {
  const VoiceHint(super.agent, this.message);

  final String message;
}

/// Não deu; [message] é o texto do core.
final class VoiceFailed extends VoiceOfAgent {
  const VoiceFailed(super.agent, this.message);

  final String message;
}
