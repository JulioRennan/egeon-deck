import 'agent_identity.dart';

/// Os retratos de agente (decisão 111): o id que o core grava → o nome na
/// tela. Os PNGs estão em `assets/avatars/<id>.png`.
///
/// A ordem conta: é dela que sai o retrato de quem não escolheu um. Retrato
/// novo entra no fim.
const agentAvatars = <String, String>{
  'pintora': 'Pintora élfica',
  'bardo': 'Bardo',
  'escultor': 'Escultor',
  'ilustradora': 'Ilustradora de chifres',
  'mago': 'Mago',
  'regente': 'Regente',
  'feiticeira': 'Feiticeira',
  'druida': 'Druida',
  'ferreiro': 'Ferreiro anão',
  'orc': 'Orc mecânico',
  'inventora': 'Inventora',
  'operador': 'Operador',
  'gnomo-lupa': 'Gnomo da lupa',
  'patrulheira': 'Patrulheira',
  'leitora': 'Leitora',
  'revisor': 'Revisor',
  'caranguejo': 'Caranguejo',
  'slime': 'Slime',
  'agua-viva': 'Água-viva',
  'nuvem-maga': 'Nuvem maga',
  'halfling': 'Halfling das gemas',
  'raposa': 'Raposa tecelã',
  'pintora-paleta': 'Pintora da paleta',
  'fotografo': 'Fotógrafo',
  'mago-tempestade': 'Mago da tempestade',
  'astrologa': 'Astróloga',
  'bruxa': 'Bruxa',
  'maestro': 'Maestro',
  'minerador': 'Minerador',
  'alquimista': 'Alquimista',
  'relojoeiro': 'Relojoeiro',
  'golem': 'Golem',
  'gato-batedor': 'Gato batedor',
  'cartografa': 'Cartógrafa',
  'juiz': 'Juiz',
  'oraculo': 'Oráculo',
  'besouro': 'Besouro',
  'cogumelo': 'Cogumelo',
  'fantasminha': 'Fantasminha',
  'dragaozinho': 'Dragãozinho',
  'd-pintora-afro': 'Pintora',
  'd-violeiro': 'Violeiro',
  'd-escultor-locs': 'Escultor',
  'd-poeta': 'Poeta',
  'd-feiticeira-trancas': 'Feiticeira',
  'd-mago-anciao': 'Mago ancião',
  'd-regente': 'Regente',
  'd-mago-estrelas': 'Mago das estrelas',
  'd-inventora': 'Inventora',
  'd-operador': 'Operador',
  'd-ferreiro': 'Ferreiro',
  'd-mecanica': 'Mecânica',
  'd-investigador': 'Investigador',
  'd-leitora': 'Leitora',
  'd-revisora': 'Revisora',
  'd-patrulheiro': 'Patrulheiro',
};

/// O retrato do agente: o escolhido ([chosen]) ou, sem escolha ou com um id que
/// este app não conhece, um tirado do id do nó — o mesmo em toda sessão.
String agentAvatar(String id, {String? chosen}) {
  if (chosen != null && agentAvatars.containsKey(chosen)) return chosen;
  final sprites = agentAvatars.keys;
  return sprites.elementAt(stableHash(id) % sprites.length);
}
