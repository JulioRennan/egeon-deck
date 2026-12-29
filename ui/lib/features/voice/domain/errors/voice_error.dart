/// O que pode dar errado num comando do modo voz.
sealed class VoiceError implements Exception {
  const VoiceError();
}

/// O core Rust recusou; [message] é o texto dele, pronto para a tela.
final class VoiceRefused extends VoiceError {
  const VoiceRefused(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A conexão com o core caiu antes da resposta.
final class VoiceOffline extends VoiceError {
  const VoiceOffline();
}
