import 'agent_identity.dart';
import '../widgets/eg/identity.dart';

/// Os itens de skill (decisão 120), por família: o id que o core grava → o nome
/// na tela. Os PNGs estão em `assets/skill_items/<id>.png`.
///
/// A ordem conta: é dela que sai o item de quem não escolheu um. Item novo
/// entra numa família nova, no fim.
const skillItemGroups = <String, Map<String, String>>{
  'Lâminas': {
    'espada': 'Espada',
    'adaga': 'Adaga',
    'machado': 'Machado',
    'cimitarra': 'Cimitarra',
    'katana': 'Katana',
    'montante': 'Montante',
    'florete': 'Florete',
    'adagas': 'Adagas cruzadas',
    'espada-gelo': 'Espada de gelo',
    'adaga-fogo': 'Adaga de fogo',
    'foice': 'Foice',
  },
  'Outras armas': {
    'arco': 'Arco',
    'aljava': 'Aljava',
    'besta': 'Besta',
    'lanca': 'Lança',
    'tridente': 'Tridente',
    'maca': 'Maça',
    'mangual': 'Mangual',
    'martelo-raio': 'Martelo do raio',
    'bumerangue': 'Bumerangue',
    'estilingue': 'Estilingue',
    'bomba': 'Bomba',
  },
  'Defesa e vestes': {
    'escudo': 'Escudo',
    'escudo-redondo': 'Escudo redondo',
    'elmo': 'Elmo',
    'peitoral': 'Peitoral',
    'manopla': 'Manopla',
    'bota': 'Bota alada',
    'capa': 'Capa',
    'coroa': 'Coroa',
    'anel': 'Anel',
    'amuleto': 'Amuleto',
    'cadeado': 'Cadeado',
    'chave': 'Chave',
  },
  'Magia e alquimia': {
    'cajado': 'Cajado',
    'cajado-vivo': 'Cajado vivo',
    'varinha': 'Varinha',
    'grimorio': 'Grimório',
    'livro-verde': 'Livro da natureza',
    'bola-de-cristal': 'Bola de cristal',
    'runa': 'Runa',
    'cristais': 'Cristais',
    'cartas': 'Cartas',
    'vela': 'Vela',
    'pocao': 'Poção',
    'frasco': 'Frasco',
    'pilao': 'Pilão',
    'caldeirao': 'Caldeirão',
  },
  'Oficina': {
    'martelo': 'Martelo',
    'chave-inglesa': 'Chave inglesa',
    'picareta': 'Picareta',
    'bigorna': 'Bigorna',
    'serrote': 'Serrote',
    'formao': 'Formão',
    'tenaz': 'Tenaz',
    'caixa-ferramentas': 'Caixa de ferramentas',
    'tesoura': 'Tesoura',
    'agulha': 'Agulha e linha',
    'compasso': 'Compasso',
    'vassoura': 'Vassoura',
    'pa': 'Pá',
    'engrenagens': 'Engrenagens',
    'passaro-corda': 'Pássaro de corda',
    'ima': 'Ímã',
    'oculos': 'Óculos de inventor',
  },
  'Arte e música': {
    'pincel': 'Pincel',
    'paleta': 'Paleta',
    'pena': 'Pena e tinteiro',
    'pena-fenix': 'Pena de fênix',
    'mascara': 'Máscara',
    'alaude': 'Alaúde',
    'harpa': 'Harpa',
    'tambor': 'Tambor',
    'sino': 'Sino',
    'corneta': 'Corneta',
  },
  'Saber e mensagem': {
    'livros': 'Livros',
    'pergaminho': 'Pergaminho',
    'mapa': 'Mapa',
    'carta': 'Carta selada',
    'astrolabio': 'Astrolábio',
    'balanca': 'Balança',
    'ampulheta': 'Ampulheta',
  },
  'Exploração': {
    'lupa': 'Lupa',
    'lanterna': 'Lanterna',
    'bussola': 'Bússola',
    'luneta': 'Luneta',
    'mochila': 'Mochila',
    'gancho': 'Gancho e corda',
    'vara-pesca': 'Vara de pesca',
    'regador': 'Regador',
    'bandeira': 'Bandeira',
    'placa': 'Placa',
    'fogueira': 'Fogueira',
  },
  'Tesouros e mantimentos': {
    'bau': 'Baú',
    'moedas': 'Bolsa de moedas',
    'diamante': 'Diamante',
    'calice': 'Cálice',
    'maca-fruta': 'Maçã',
    'pao': 'Pão',
    'caneca': 'Caneca',
  },
};

/// Todos os itens, na ordem das famílias.
final skillItems = <String, String>{
  for (final group in skillItemGroups.values) ...group,
};

/// O item e a cor com que uma skill aparece.
typedef SkillFigure = ({String item, Identity color});

/// O item e a cor automáticos de uma skill, tirados do [name]: os mesmos em
/// toda sessão. Item em [taken] é pulado, para duas skills da mesma lista não
/// saírem iguais.
SkillFigure autoSkillFigure(String name, {Set<String> taken = const {}}) {
  final ids = skillItems.keys.toList();
  final hash = stableHash(name);
  var at = hash % ids.length;
  for (var i = 0; i < ids.length && taken.contains(ids[at]); i++) {
    at = (at + 1) % ids.length;
  }
  return (
    item: ids[at],
    color: Identity.values[(hash ~/ ids.length) % Identity.values.length],
  );
}
