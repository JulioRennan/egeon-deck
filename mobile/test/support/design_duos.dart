import 'package:egeon_client/core/adapters/egeon_socket_client.dart';

import 'design_team.dart';
import 'fake_computer.dart';

int _ms(int hour, int minute, {int day = 29}) =>
    DateTime(2026, 12, day, hour, minute).millisecondsSinceEpoch;

EgeonMessage _item(String id, String text, [String state = 'pending']) => {
  'id': id,
  'text': text,
  'state': state,
};

/// A busca, pronta e com o que conferir.
EgeonMessage readyJob({String state = 'ready', bool web = true}) => {
  'id': 'busca',
  'title': 'Busca na vitrine',
  'request': 'Quero buscar produto na vitrine',
  'project': 'loja',
  'state': state,
  'workbench': 'loja',
  'base': 'main',
  'done': 4,
  'total': 4,
  'items': [
    for (final (i, text) in const [
      'Campo de busca no alto',
      'Filtra pelo nome',
      'Aviso sem resultado',
      'Limpar traz tudo de volta',
    ].indexed)
      _item('$i', text, 'verified'),
  ],
  'result': {'tab': web ? designPage : designDocument, 'web': web},
  'checks': [
    {'text': 'Buscar “tigela” mostra só a Tigela', 'seen': true},
    {'text': 'Busca sem resultado mostra o aviso'},
    {'text': 'Limpar a busca traz tudo de volta'},
  ],
  'created_at': _ms(9, 2),
};

EgeonMessage workingJob({
  String state = 'working',
  String? question,
  String? pause,
}) => {
  'id': 'pedidos',
  'title': 'Teste da rota de pedidos',
  'request': 'A rota de pedidos ainda está sem teste',
  'project': 'loja',
  'state': state,
  'workbench': 'vitrine',
  'base': 'main',
  'question': ?question,
  'pause': ?pause,
  'done': 2,
  'total': 5,
  'items': [
    _item('0', 'Lista os pedidos de quem entrou', 'verified'),
    _item('1', 'Devolve 401 sem login', 'verified'),
    _item('2', 'Cobre a última página', pause == null ? 'doing' : 'pending'),
    _item('3', 'Filtra por situação'),
    _item('4', 'Roda junto com os outros'),
  ],
  'created_at': _ms(9, 2),
};

EgeonMessage _past(String id, String title, int hour, int minute, int day) => {
  'id': id,
  'title': title,
  'project': 'loja',
  'state': 'merged',
  'base': 'main',
  'closed_at': _ms(hour, minute, day: day),
};

EgeonMessage line(
  String by,
  int hour,
  int minute, [
  String text = '',
  EgeonMessage? card,
]) => {'by': by, 'at': _ms(hour, minute), 'text': text, 'card': ?card};

/// O Egeon do desenho: uma pronta, uma andando, uma na fila e duas de hoje.
EgeonMessage designDuo({
  List<EgeonMessage>? jobs,
  EgeonMessage? showing,
  List<EgeonMessage>? lines,
}) {
  final tasks =
      jobs ??
      [
        workingJob(),
        readyJob(),
        {
          'id': 'fotos',
          'title': 'Trocar as fotos dos produtos',
          'project': 'loja',
          'state': 'queued',
          'waits': {
            'why': 'after',
            'tasks': ['busca'],
          },
        },
        _past('preco', 'Corrigir o preço no carrinho', 8, 20, 29),
        _past('entrega', 'Atualizar o texto da entrega', 8, 5, 29),
        _past('rodape', 'Arrumar o rodapé', 17, 40, 28),
      ];
  final states = [for (final t in tasks) t['state']];
  return {
    'id': 'egeon',
    'name': 'Egeon',
    'face': 'dragao',
    'projects': ['loja'],
    'mood': 'waiting_you',
    'waiting': states
        .where((s) => const {'ready', 'asking', 'blocked'}.contains(s))
        .length,
    'queued': states.where((s) => s == 'queued').length,
    'tasks': tasks,
    'lines':
        lines ??
        [
          line(
            'you',
            9,
            2,
            'Quero buscar produto na vitrine. E a rota de pedidos ainda está '
                'sem teste.',
          ),
          line(
            'duo',
            9,
            3,
            'Abri duas bancadas. A busca eu te mostro funcionando; os testes '
                'eu confiro sozinho.',
            {'kind': 'task', 'task': 'pedidos'},
          ),
          line(
            'duo',
            9,
            41,
            'A busca ficou pronta. Dá para mexer nela aí no celular.',
            {'kind': 'delivery', 'task': 'busca'},
          ),
        ],
    'routines': [
      {
        'id': 'r1',
        'name': 'Ver as issues',
        'when': {'kind': 'daily', 'at': '08:00'},
        'next_at': _ms(8, 0, day: 30),
      },
    ],
    'showing': ?showing,
  };
}

EgeonMessage _other(
  String id,
  String name,
  String face, [
  List<EgeonMessage> jobs = const [],
]) => {
  'id': id,
  'name': name,
  'face': face,
  'mood': jobs.isEmpty ? 'idle' : 'following',
  'tasks': jobs,
};

/// Os cinco Duos do desenho, com o [first] no alto.
EgeonMessage designDuos([EgeonMessage? first, bool alone = false]) => {
  'duos': [
    if (!alone) ...[
      _other('agro', 'AgroSmart', 'kitsune', [
        {
          'id': 'sensores',
          'title': 'Ler os sensores',
          'project': 'blog',
          'state': 'working',
          'workbench': 'blog',
        },
      ]),
    ],
    first ?? designDuo(),
    if (!alone) ...[
      _other('site', 'Site', 'unicornio'),
      _other('clarinha', 'Clarinha', 'coruja-lunar'),
      _other('estudos', 'Estudos', 'grifo'),
    ],
  ],
  'benches': <Object?>[],
};

FakeComputer duoComputer({
  EgeonMessage? first,
  bool alone = false,
  bool calm = false,
}) {
  final computer = designComputer(calm: calm);
  computer.topics['duos'] = designDuos(first, alone);
  return computer;
}
