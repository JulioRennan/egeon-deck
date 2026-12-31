import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/features/canvas/domain/errors/canvas_error.dart';
import 'package:egeon_client/features/chat/domain/errors/chat_error.dart';
import 'package:egeon_client/features/duo/domain/errors/duo_error.dart';
import 'package:egeon_client/features/library/domain/errors/library_error.dart';
import 'package:egeon_client/features/node/agent/domain/errors/agent_error.dart';
import 'package:egeon_client/features/node/queue/domain/errors/queue_error.dart';
import 'package:egeon_client/features/node/terminal/domain/errors/terminal_error.dart';
import 'package:egeon_client/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_client/features/processes/domain/errors/processes_error.dart';
import 'package:egeon_client/features/skills/domain/errors/skills_error.dart';
import 'package:egeon_client/features/workbench/domain/errors/workbench_error.dart';
import 'package:egeon_ds/commons/widgets/eg/toast.dart';
import 'package:flutter/widgets.dart';

const offlineWords =
    'Sem conexão com o computador. Tente de novo quando voltar.';

/// O que dizer de um [error] do computador; nulo se não é um erro dele.
String? wordsOf(Object error) => switch (error) {
  ChatRefused(:final message) ||
  DuoRefused(:final message) ||
  QueueRefused(:final message) ||
  AgentRefused(:final message) ||
  TerminalRefused(:final message) ||
  CanvasRefused(:final message) ||
  LibraryRefused(:final message) ||
  PreviewRefused(:final message) ||
  ProcessesRefused(:final message) ||
  SkillsRefused(:final message) ||
  WorkbenchRefused(:final message) => message,
  EgeonCommandError(:final message) => message,
  ChatOffline() ||
  DuoOffline() ||
  QueueOffline() ||
  AgentOffline() ||
  TerminalOffline() ||
  CanvasOffline() ||
  LibraryOffline() ||
  PreviewOffline() ||
  ProcessesOffline() ||
  SkillsOffline() ||
  WorkbenchOffline() ||
  EgeonDisconnected() => offlineWords,
  _ => null,
};

/// Faz o que a pessoa pediu ao computador e, se ele recusar, conta por quê.
/// Falso se não deu.
Future<bool> attempt(BuildContext context, Future<void> Function() ask) async {
  try {
    await ask();
    return true;
  } on Exception catch (error) {
    final words = wordsOf(error);
    if (words == null) rethrow;
    if (context.mounted) {
      showToast(context, title: words, tone: ToastTone.danger);
    }
    return false;
  }
}
