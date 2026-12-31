import 'package:egeon_deck/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_template.dart';
import 'package:egeon_deck/features/node/agent/presentation/widgets/saved_texts.dart';
import 'package:flutter_test/flutter_test.dart';

ComponentInfo _agent(
  String name, {
  String? prompt,
  String? rules,
  Map<String, CliOverrides> byAgent = const {},
}) => ComponentInfo(
  name: name,
  kind: NodeKind.agent,
  subtitle: '',
  template: NodeTemplate(
    name: name,
    kind: NodeKind.agent,
    agent: 'claude',
    prompt: prompt,
    rules: rules,
    byAgent: byAgent,
  ),
);

/// Papéis e regras salvos saem dos componentes: não há biblioteca à parte.
void main() {
  test('o mesmo papel em dois componentes aparece uma vez, com o uso', () {
    final roles = savedRoles([
      _agent('revisor', prompt: 'Revisa PRs.'),
      _agent('revisor-2', prompt: ' Revisa PRs. '),
      _agent('front', prompt: 'Cuida das telas.'),
      _agent('vazio'),
    ]);
    expect(roles.map((r) => (r.name, r.uses)), [('revisor', 2), ('front', 1)]);
  });

  test('o papel do CLI vence o geral, e o terminal comum não entra', () {
    final roles = savedRoles([
      _agent(
        'qa',
        prompt: 'geral',
        byAgent: const {'claude': CliOverrides(prompt: 'do claude')},
      ),
      ComponentInfo(
        name: 'dev',
        kind: NodeKind.shell,
        subtitle: '',
        prompt: 'não é agente',
        template: const NodeTemplate(name: 'dev', kind: NodeKind.shell),
      ),
    ]);
    expect(roles.map((r) => r.text), ['do claude']);
  });

  test('as regras somam linha a linha, sem repetir', () {
    final rules = savedRules([
      _agent('a', rules: 'Responda em português.\n\nNão dê push.'),
      _agent('b', rules: 'Responda em português.'),
    ]);
    expect(rules.map((r) => (r.text, r.uses)), [
      ('Responda em português.', 2),
      ('Não dê push.', 1),
    ]);
  });
}
