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

/// Os retratos que passaram a ser rosto de Duo (decisão 140). Continuam em
/// [agentAvatars] por causa de quem já tinha escolhido um deles.
const duoCritters = <String>[
  'caranguejo',
  'slime',
  'agua-viva',
  'nuvem-maga',
  'besouro',
  'cogumelo',
  'fantasminha',
  'dragaozinho',
];

/// Os retratos de agente na ordem em que aparecem para escolher.
const agentAvatarGroups = <String, List<String>>{
  'Artistas': [
    'pintora',
    'd-pintora-afro',
    'ilustradora',
    'd-violeiro',
    'raposa',
    'd-escultor-locs',
    'fotografo',
    'd-poeta',
    'bardo',
    'escultor',
    'halfling',
    'pintora-paleta',
  ],
  'Maestros e magos': [
    'mago',
    'd-feiticeira-trancas',
    'druida',
    'd-mago-anciao',
    'astrologa',
    'd-regente',
    'bruxa',
    'd-mago-estrelas',
    'regente',
    'feiticeira',
    'mago-tempestade',
    'maestro',
  ],
  'Artífices': [
    'ferreiro',
    'd-inventora',
    'orc',
    'd-operador',
    'alquimista',
    'd-ferreiro',
    'golem',
    'd-mecanica',
    'inventora',
    'operador',
    'minerador',
    'relojoeiro',
  ],
  'Pesquisa e revisão': [
    'gnomo-lupa',
    'd-investigador',
    'gato-batedor',
    'd-leitora',
    'juiz',
    'd-revisora',
    'oraculo',
    'd-patrulheiro',
    'patrulheira',
    'cartografa',
    'revisor',
    'leitora',
  ],
};

/// Os de todos os grupos, em sequência.
final offeredAvatars = [for (final group in agentAvatarGroups.values) ...group];

/// O retrato do agente: o escolhido ([chosen]) ou, sem escolha ou com um id que
/// este app não conhece, um tirado do id do nó — o mesmo em toda sessão.
String agentAvatar(String id, {String? chosen}) {
  if (chosen != null && agentAvatars.containsKey(chosen)) return chosen;
  final hash = stableHash(id);
  final drawn = agentAvatars.keys.elementAt(hash % agentAvatars.length);
  // Sortear só entre os oferecidos trocaria o rosto de todo mundo: sorteia de
  // novo apenas quem cairia num que hoje é do Duo.
  return duoCritters.contains(drawn)
      ? offeredAvatars[hash % offeredAvatars.length]
      : drawn;
}
