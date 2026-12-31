import 'package:egeon_client/features/node/agent/domain/repository/node_form_repository.dart';

import '../../../node/agent/domain/errors/agent_error.dart';
import '../entities/duo_agent.dart';
import '../entities/duo_profile.dart';
import '../errors/duo_error.dart';
import '../repository/duo_repository.dart';

/// Criar, ajustar e dispensar um Duo.
class ShapeDuo {
  const ShapeDuo(this._duos, this._forms);

  final DuoRepository _duos;
  final NodeFormRepository _forms;

  /// O que o CLI dele oferece: modelos, esforços e contas.
  Future<DuoAgentChoices> agent() async {
    try {
      final form = await _forms.openComponent(null);
      final screen = await _forms.screen(
        null,
        template: form.template,
        cli: DuoAgentChoices.cli,
      );
      return DuoAgentChoices(clis: form.clis, screen: screen);
    } on AgentRefused catch (error) {
      throw DuoRefused(error.message);
    } on AgentOffline {
      throw const DuoOffline();
    }
  }

  /// Sem id, cria: só volta depois que o agente respondeu a uma pergunta de
  /// teste.
  Future<void> save(DuoProfile profile) =>
      profile.id.isEmpty ? _duos.create(profile) : _duos.update(profile);

  Future<void> dismiss(String duo) => _duos.dismiss(duo);
}
