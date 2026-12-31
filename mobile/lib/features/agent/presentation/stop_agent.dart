import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/node/agent/domain/errors/agent_error.dart';
import 'package:egeon_client/features/node/agent/domain/repository/agent_repository.dart';
import 'package:egeon_client/features/node/terminal/domain/entities/terminal_key.dart';
import 'package:egeon_client/features/node/terminal/domain/repository/terminal_repository.dart';
import 'package:flutter/widgets.dart';

import '../../../commons/widgets/attempt.dart';
import '../../../core/adapters/injector.dart';

/// Interrompe o turno. Só o agente sem terminal (ACP) tem comando para isso; nos
/// outros é o Esc, como se faz no teclado.
Future<void> stopAgent(
  BuildContext context,
  String bench,
  ChatParticipantInfo agent,
) => attempt(context, () async {
  try {
    await inject<AgentRepository>(bench).cancelTurn(agent.id);
  } on AgentRefused {
    final screen = agent.screen;
    if (screen == null) rethrow;
    await inject<TerminalRepository>().sendKey(
      screen,
      const TerminalKey(key: 'escape'),
    );
  }
});
