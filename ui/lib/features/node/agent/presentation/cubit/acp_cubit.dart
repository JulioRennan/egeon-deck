import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/errors/agent_error.dart';
import '../../domain/usecase/cancel_agent_turn.dart';
import '../../domain/usecase/login_agent.dart';

part 'acp_state.dart';

/// Os comandos de um nó sem terminal: parar o turno e entrar. O estado do nó
/// (subindo, pronto, pedindo login) vem do card, que o core atualiza; aqui só
/// vive o pedido em andamento e a recusa dele.
class AcpCubit extends Cubit<AcpState> {
  AcpCubit({required this.nodeId, required this._cancel, required this._login})
    : super(const AcpIdle());

  final String nodeId;
  final CancelAgentTurn _cancel;
  final LoginAgent _login;

  /// Comando é "mande e siga": se o core recusar, o estado que ele mandar a
  /// seguir (atividade do nó) já corrige a tela, então a recusa não se mostra.
  void cancelTurn() => unawaited(
    _cancel(nodeId).catchError((_) {}, test: (error) => error is AgentError),
  );

  void login(String method) {
    emit(AcpLoggingIn(method));
    unawaited(_requestLogin(method));
  }

  Future<void> _requestLogin(String method) async {
    try {
      await _login(nodeId, method);
      if (!isClosed) emit(const AcpIdle());
    } on AgentRefused catch (error) {
      if (!isClosed) emit(AcpRefused(error.message));
    } on AgentOffline {
      // O card volta sozinho quando o core reconecta.
      if (!isClosed) emit(const AcpIdle());
    }
  }
}
