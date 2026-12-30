import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/node/agent/domain/entities/form_name.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_submit.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_target.dart';
import '../../domain/errors/agent_error.dart';
import '../../domain/usecase/node_form_actions.dart';

part 'form_name_state.dart';

/// Pergunta ao core, a cada tecla, o nome e o endereço do terminal.
class FormNameCubit extends Cubit<FormNameState> {
  FormNameCubit({required this.target, required this._actions})
    : super(const FormNameWaiting());

  final NodeFormTarget target;
  final NodeFormActions _actions;
  var _asked = 0;

  Future<void> read(FormFields fields) async {
    final ask = ++_asked;
    try {
      final name = await _actions.name(target, fields);
      // Só a última pergunta vale: a resposta de uma tecla antiga pode chegar
      // depois.
      if (!isClosed && ask == _asked) emit(FormNameKnown(name));
    } on AgentError {
      // É só a prévia: quem dá o nome é o core, ao criar.
    }
  }
}
