import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_screen.dart';

/// O que se pode escolher para o agente do Duo: o mesmo catálogo do formulário
/// de componente, na tela do CLI com que ele trabalha.
class DuoAgentChoices {
  const DuoAgentChoices({required this.clis, required this.screen});

  /// Por enquanto ele só pensa e só abre bancadas com este.
  static const cli = 'claude';

  final List<CliChoice> clis;
  final NodeScreen screen;

  bool get available => clis.any((c) => c.key == cli);
}
