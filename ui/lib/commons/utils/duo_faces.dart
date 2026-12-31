/// Os rostos do Duo (decisão 140): o id que o core grava → o nome na tela, na
/// ordem em que aparecem para escolher. As imagens estão em
/// `assets/duos/<id>.png`.
const duoFaceGroups = <String, Map<String, String>>{
  'Criaturas': {
    'dragao': 'Dragão',
    'hidra': 'Hidra',
    'unicornio': 'Unicórnio',
    'kitsune': 'Kitsune',
    'grifo': 'Grifo',
    'kraken': 'Kraken',
    'fenix': 'Fênix',
    'pegaso': 'Pégaso',
    'cerbero': 'Cérbero',
    'minotauro': 'Minotauro',
    'coruja-lunar': 'Coruja lunar',
    'esfinge': 'Esfinge',
    'yeti': 'Yeti',
    'gargula': 'Gárgula',
    'cocatriz': 'Cocatriz',
    'jackalope': 'Jackalope',
  },
  'Bichinhos': {
    'caranguejo': 'Caranguejo',
    'slime': 'Slime',
    'agua-viva': 'Água-viva',
    'nuvem-maga': 'Nuvem maga',
    'besouro': 'Besouro',
    'cogumelo': 'Cogumelo',
    'fantasminha': 'Fantasminha',
    'dragaozinho': 'Dragãozinho',
  },
};

final duoFaces = {for (final group in duoFaceGroups.values) ...group};

/// O rosto [chosen], ou o primeiro quando este app não o conhece: um Duo criado
/// numa versão mais nova continua tendo cara.
String duoFace(String chosen) =>
    duoFaces.containsKey(chosen) ? chosen : duoFaces.keys.first;
