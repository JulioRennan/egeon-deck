import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/shell_name.dart';
import '../../domain/errors/agent_error.dart';
import '../../domain/usecase/node_form_actions.dart';
import 'node_form_cubit.dart';

part 'shell_name_state.dart';

/// Pergunta ao core, a cada tecla, o nome e o endereço do terminal comum.
class ShellNameCubit extends Cubit<ShellNameState> {
  ShellNameCubit({required this.target, required this._actions})
    : super(const ShellNameWaiting());

  final NodeFormTarget target;
  final NodeFormActions _actions;
  var _asked = 0;

  Future<void> read({required String name, required String command}) async {
    final ask = ++_asked;
    try {
      final shell = await _actions.shellName(
        target.workbenchId,
        name: name,
        command: command,
        nodeId: target.nodeId,
      );
      // Só a última pergunta vale: a resposta de uma tecla antiga pode chegar
      // depois.
      if (!isClosed && ask == _asked) emit(ShellNameKnown(shell));
    } on AgentError {
      // É só a prévia: quem dá o nome é o core, ao criar.
    }
  }
}
