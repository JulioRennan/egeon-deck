/// Os passos da voz como o core os conta: quem liga o modo de voz do CLI,
/// segura a tecla dele e lê o que foi transcrito é o core.
enum VoicePhase {
  /// Ligando o modo de voz do CLI.
  enabling,

  /// A tecla está apertada e o CLI ainda não ouve.
  warming,
  recording,
  transcribing,

  /// Transcrito e enviado ao agente.
  sent,
  error,

  /// Acabou sem mandar nada; pode vir com um recado.
  idle;

  static VoicePhase fromWire(Object? raw) =>
      values.firstWhere((p) => p.name == raw, orElse: () => idle);
}

/// Um evento `voice` do tópico do chat; fica fora do diff de linhas.
class VoiceEvent {
  const VoiceEvent({
    required this.node,
    required this.phase,
    this.message = '',
  });

  final String node;
  final VoicePhase phase;

  /// O texto do core para a tela: o erro, o aviso de quando liga o modo de
  /// voz, ou o recado de quem acabou sem mandar nada.
  final String message;

  factory VoiceEvent.fromMap(Map<String, Object?> map) => VoiceEvent(
    node: map['node']! as String,
    phase: VoicePhase.fromWire(map['state']),
    message: map['message'] as String? ?? '',
  );
}
