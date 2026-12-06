part of 'acp_cubit.dart';

/// O pedido que a tela fez ao nó sem terminal.
sealed class AcpState {
  const AcpState();
}

final class AcpIdle extends AcpState {
  const AcpIdle();
}

/// O login pedido por [method]: o agente abre o navegador e responde depois.
final class AcpLoggingIn extends AcpState {
  const AcpLoggingIn(this.method);

  final String method;
}

/// O core recusou; [message] é o texto dele.
final class AcpRefused extends AcpState {
  const AcpRefused(this.message);

  final String message;
}
