import 'package:egeon_client/core/adapters/egeon_socket_client.dart';

import 'fake_computer.dart';

/// O computador do desenho (`design/mobile`): as mesmas bancadas, os mesmos
/// agentes e as mesmas falas, para pôr a tela ao lado da prancha.
final designNow = DateTime(2026, 12, 29, 20, 23);

String _at(int hour, int minute, [int second = 0]) =>
    DateTime(2026, 12, 29, hour, minute, second).toUtc().toIso8601String();

int _ago(int seconds) =>
    designNow.subtract(Duration(seconds: seconds)).millisecondsSinceEpoch ~/
    1000;

typedef _Who = ({
  String name,
  String avatar,
  String color,
  String about,
  String model,
  String cli,
});

const _maestro = (
  name: 'maestro',
  avatar: 'maestro',
  color: 'sand',
  about: 'Orquestra a bancada',
  model: 'Opus 5.5',
  cli: 'claude',
);
const _front = (
  name: 'front',
  avatar: 'd-pintora-afro',
  color: 'iris',
  about: 'Interface da loja',
  model: 'Sonnet 5.5',
  cli: 'claude',
);
const _back = (
  name: 'back',
  avatar: 'd-ferreiro',
  color: 'jade',
  about: 'APIs e banco',
  model: 'Sonnet 5.5',
  cli: 'claude',
);
const _revisor = (
  name: 'revisor',
  avatar: 'gnomo-lupa',
  color: 'slate',
  about: 'Revisão de código',
  model: 'gpt-5',
  cli: 'codex',
);
const _gateway = (
  name: 'gateway',
  avatar: 'd-operador',
  color: 'sky',
  about: 'Pagamentos',
  model: 'Opus 5.5',
  cli: 'claude',
);
const _layout = (
  name: 'layout',
  avatar: 'raposa',
  color: 'clay',
  about: 'Vitrine e estilo',
  model: 'Sonnet 5.5',
  cli: 'claude',
);
const _redatora = (
  name: 'redatora',
  avatar: 'd-poeta',
  color: 'mauve',
  about: 'Textos do blog',
  model: 'Sonnet 5.5',
  cli: 'claude',
);

const _caixa = (
  name: 'caixa',
  avatar: 'slime',
  color: 'jade',
  about: 'Carrinho',
  model: 'Sonnet 5.5',
  cli: 'claude',
);

EgeonMessage _bench(
  String id,
  String color, {
  int agents = 1,
  bool live = true,
  EgeonMessage activity = const {},
  EgeonMessage? editor,
}) => {
  'id': id,
  'name': id,
  'path': id == 'vitrine'
      ? '/Users/ana/projetos/loja'
      : '/Users/ana/projetos/$id',
  'project': id == 'vitrine' || id == 'checkout' ? 'loja' : id,
  'color': color,
  'live': live,
  'agents': agents,
  'activity': activity,
  'clock': {'running': 112.0, 'waiting': 56.0, 'failed': 0.0},
  'editor': ?editor,
};

/// As abas da janela de prévia do computador, na conta do `workspaces`: cada uma
/// com quem a abriu.
EgeonMessage previewEditor(Map<String, String> openers, String? active) => {
  'pane': 'preview',
  'preview': {'tabs': openers.keys.toList(), 'active': active},
  'opened_by': openers,
};

const designPage = 'http://localhost:5173/';
const designDocument = 'preview:docs/pedidos.md';

/// O documento que o back está escrevendo; sem [ending], antes do último trecho.
String designText({bool ending = true}) =>
    '''
# Rota de pedidos

O que `GET /pedidos` responde.

## Casos cobertos

- Lista os pedidos de quem entrou
- Devolve 401 sem login
- Filtra por situação

## Resposta

```json
{
  "itens": [
    { "id": 1042, "total": 189.9 }
  ],
  "proxima": 2
}
```
${ending ? '''

## O que falta

A última página ainda não tem teste: o banco de exemplo só tem 12 pedidos. Vou criar 45 e conferir a página 3.
''' : ''}''';

/// O arquivo [path] como o computador o manda. [writer] está no meio da resposta
/// em que mexeu nele; [by] foi o último, há [ago] segundos.
EgeonMessage fileNow(
  String path, {
  String? text,
  String? writer,
  String by = 'back',
  String kind = 'edit',
  int ago = 12,
}) => {
  'path': path,
  'exists': text != null,
  'binary': false,
  'too_large': false,
  'text': ?text,
  'last': {
    'node': by,
    'kind': kind,
    'at': designNow.subtract(Duration(seconds: ago)).toUtc().toIso8601String(),
  },
  'locked_by': writer,
};

/// O quadro da bancada quando [by] grava [path]; [added] muda a cada gravação.
EgeonMessage filesNow({
  required String path,
  required String by,
  required int added,
}) => {
  'root': '/Users/ana/projetos/loja',
  'changes': [
    {
      'node': by,
      'files': [
        {
          'path': path,
          'at': designNow.toUtc().toIso8601String(),
          'added': added,
          'removed': 0,
        },
      ],
    },
  ],
};

EgeonMessage _project(String id, List<String> benches) => {
  'id': id,
  'name': id,
  'path': '/Users/ana/projetos/$id',
  'workbenches': benches,
};

EgeonMessage _person(_Who who, String activity, [String status = '']) => {
  'id': who.name,
  'address': 'x/${who.name}',
  'is_agent': true,
  'activity': activity,
  'needs_attention': activity == 'asking',
  'status': status,
  'screen': 'tela.${who.name}',
  'maestro': who.name == 'maestro',
  'avatar': who.avatar,
  'color': who.color,
  'description': who.about,
};

EgeonMessage _ref(String id) => {
  'id': id,
  'address': 'x/$id',
  'is_agent': true,
};

EgeonMessage _block(String key, String kind, EgeonMessage more) => {
  'id': '$key-$kind-${more.length}-${more['n'] ?? 0}',
  'message_key': key,
  'kind': kind,
  ...more,
};

EgeonMessage _said(String key, String to, String text, String at) =>
    _block(key, 'prompt', {'to': _ref(to), 'text': text, 'at': at});

List<EgeonMessage> _reply(
  String key,
  String from,
  String text,
  String at, [
  List<EgeonMessage> steps = const [],
]) => [
  _block(key, 'header', {'from': _ref(from), 'at': at}),
  ...steps,
  _block(key, 'prose', {
    'from': _ref(from),
    'blocks': [
      {
        'kind': 'paragraph',
        'spans': [
          {'kind': 'plain', 'text': text},
        ],
      },
    ],
  }),
];

EgeonMessage _doing(String key, String from, String glyph, String text) =>
    _block(key, 'status', {
      'from': _ref(from),
      'live': {
        'state': 'step',
        'step': {'glyph': glyph, 'text': text},
      },
    });

EgeonMessage _step(int n, String glyph, String text, [List<String>? diff]) =>
    _block('m3', 'step', {
      'n': n,
      'from': _ref('front'),
      'step': {'glyph': glyph, 'text': text, 'diff': ?diff},
      'expanded': diff != null,
    });

EgeonMessage _chat(
  List<EgeonMessage> people,
  List<EgeonMessage> blocks, {
  List<EgeonMessage> asks = const [],
  List<EgeonMessage> queues = const [],
}) => {
  'workbench': '',
  'rev': 1,
  'ops': [
    {'op': 'reset', 'blocks': blocks},
    {'op': 'participants', 'list': people},
    {'op': 'queues', 'list': queues},
    {'op': 'permissions', 'list': asks},
  ],
};

EgeonMessage _pill(String amount) => {
  'pill': {'text': amount},
};

EgeonMessage _usageRow(
  String name,
  String? tag,
  String amount,
  double part,
  String tokens,
) => {
  'name': name,
  'tag': ?tag,
  'amount': amount,
  'fraction': part,
  'detail': '$tokens tokens',
};

EgeonMessage _card(_Who who, List<double> frame, String state, String label) =>
    {
      'id': who.name,
      'address': 'loja/${who.name}',
      'type': 'agent',
      'name': who.name,
      'agent': who.cli,
      'avatar': who.avatar,
      'color': who.color,
      'description': who.about,
      'maestro': who.name == 'maestro',
      'screen': 'tela.${who.name}',
      'activity': {
        'state': state,
        'label': label,
        'needs_attention': state == 'asking',
      },
      'frame': {'x': frame[0], 'y': frame[1], 'w': frame[2], 'h': frame[3]},
    };

EgeonMessage _component(_Who who) => {
  'name': who.name,
  'kind': 'agent',
  'subtitle': who.about,
  'model': who.model,
  'template': {
    'name': who.name,
    'kind': 'agent',
    'agent': who.cli,
    'avatar': who.avatar,
    'color': who.color,
    'description': who.about,
    'prompt':
        'Integra meios de pagamento e webhooks. Testa sempre no sandbox antes '
        'de tocar em produção.',
    'by_agent': {
      who.cli: {'model': who.model, 'effort': 'high'},
    },
  },
};

EgeonMessage _template(
  String name,
  Map<_Who, List<double>> team,
  List<(String, String)> links, {
  List<double>? shell,
}) {
  EgeonMessage frame(List<double> at) => {
    'x': at[0],
    'y': at[1],
    'w': 460,
    'h': 320,
  };
  return {
    'name': name,
    'nodes': team.length + (shell == null ? 0 : 1),
    'agents': team.length,
    'shells': shell == null ? 0 : 1,
    'cards': [
      for (final MapEntry(key: who, value: at) in team.entries)
        {
          'id': who.name,
          'type': 'agent',
          'avatar': who.avatar,
          'color': who.color,
          'description': who.about,
          'agent': who.cli,
          'model': who.model,
          'maestro': who.name == 'maestro',
          'frame': frame(at),
        },
      if (shell != null)
        {'id': 'servidor', 'type': 'shell', 'frame': frame(shell)},
    ],
    'links': [
      for (final (a, b) in links) {'a': a, 'b': b, 'a_to_b': true},
    ],
  };
}

const _skills = {
  'interface': ('pincel', 'iris'),
  'acessibilidade': ('escudo', 'jade'),
  'estilo da casa': ('grimorio', 'sand'),
  'revisão': ('lupa', 'slate'),
  'webhooks': ('chave', 'sand'),
  'segredos': ('cadeado', 'slate'),
  'testes': ('martelo-raio', 'sky'),
  'textos': ('pena', 'mauve'),
  'arquitetura': ('mapa', 'clay'),
  'carga': ('bomba', 'orchid'),
  'commits': ('bussola', 'teal'),
  'migrações': ('pocao', 'orchid'),
};

EgeonMessage _carries(String node, List<String> names) => {
  'node': node,
  'kind': 'agent',
  'delivery': 'index',
  'linked': names,
  'effective': [
    for (final name in names) {'name': name, 'from': 'node'},
    for (final name in const ['estilo da casa', 'commits'])
      if (!names.contains(name)) {'name': name, 'from': 'global'},
  ],
};

EgeonMessage _agent(String model) => {
  'kind': 'agent',
  'agent': {
    'model_title': model,
    'models': [
      {'label': 'padrão', 'value': null, 'selected': false},
      {'label': model, 'value': model, 'selected': true},
    ],
    'offers_model': true,
    'dial': {
      'levels': ['low', 'medium', 'high'],
      'index': 1,
      'auto': false,
      'label': 'médio',
    },
    'ultracode': {'on': false, 'available': true},
    'context': {'used': 11000, 'window': 200000},
    'clearable': true,
  },
};

EgeonMessage _queue(String to, List<EgeonMessage> items) => {
  'kind': 'queue',
  'queue': {
    'items': items,
    'auto': true,
    'destination': to,
    'pending': items.where((i) => i['status'] == 'pending').length,
  },
};

EgeonMessage _process(
  int pid,
  String? node,
  String command, {
  bool orphan = false,
}) => {
  'pid': pid,
  'node': ?node,
  'orphan': orphan,
  'age': '42 min',
  'command': command,
};

const _routes = '''
import { lista } from './pedidos';

// Só os pedidos de quem entrou.
export async function pedidos(req, res) {
\tconst conta = await quemEntrou(req);
\tif (!conta) return res.status(401).end();
\tres.json(await lista({ conta, situacao: req.query.situacao, pagina: req.query.pagina ?? 1 }));
}
''';

EgeonMessage _benches(bool calm, EgeonMessage editor) => {
  'kind': 'workspaces',
  'workspaces': [
    {
      'id': 'estudio',
      'name': 'Estúdio',
      'projects': [
        _project('loja', ['loja', 'vitrine', 'checkout']),
        _project('blog', ['blog']),
        _project('pagamentos', ['pagamentos']),
      ],
    },
  ],
  'workbenches': [
    _bench(
      'loja',
      'blue',
      agents: 4,
      activity: {'attention': calm ? 0 : 1, 'working': 1},
      editor: editor,
    ),
    _bench('pagamentos', 'sand', activity: {'attention': calm ? 0 : 1}),
    _bench('vitrine', 'pink', activity: {'working': 1}),
    _bench('blog', 'teal', activity: {'done': 1}),
    _bench('checkout', 'purple', live: false),
  ],
};

/// [calm] é a hora em que ninguém precisa de você. [steps] abre o balão com os
/// passos no lugar da conversa do maestro. [opened] põe nela o aviso da prévia
/// que o front abriu; [previews] diz quem abriu cada aba e [seen], a que o
/// computador mostra.
FakeComputer designComputer({
  bool calm = false,
  bool steps = false,
  bool opened = false,
  Map<String, String> previews = const {
    designPage: 'front',
    designDocument: 'back',
  },
  String? seen = designDocument,
}) {
  final computer = FakeComputer();
  final asking = calm ? 'working' : 'asking';
  final open = {...previews};
  EgeonMessage benches() => _benches(calm, previewEditor(open, seen));
  computer.news['preview_close'] = (asked) {
    open.remove(asked['tab']);
    if (!open.containsKey(seen)) seen = open.keys.firstOrNull;
    computer.say({
      'topic': 'workspaces',
      ...computer.topics['workspaces'] = benches(),
    });
  };
  computer.topics.addAll({
    'workspaces': benches(),
    'duos': {'duos': <Object?>[], 'benches': <Object?>[]},
    'chat/loja': _chat(
      [
        _person(_maestro, 'awaiting', 'aguardando front'),
        _person(_front, asking),
        _person(_back, 'working'),
        _person(_revisor, 'ready'),
      ],
      [
        if (steps) ...[
          _block('m3', 'header', {'from': _ref('front'), 'at': _at(20, 21)}),
          _block('m3', 'group', {
            'from': _ref('front'),
            'count': 3,
            'summary': 'Leu 2 arquivos e editou 1',
            'level': 'titles',
          }),
          _step(1, '→', 'Leu produtos.ts'),
          _step(2, '→', 'Leu Vitrine.tsx'),
          _step(3, '±', 'Editou Vitrine.tsx', [
            '@@ -41,3 +41,7 @@',
            '   return (',
            '-    <Grade itens={lista} />',
            '+    lista.length === 0',
            '+      ? <Vazio>',
            '+          Nenhum produto encontrado.',
            '+        </Vazio>',
            '+      : <Grade itens={lista} />',
            '   );',
          ]),
          _reply(
            'm3',
            'front',
            'A vitrine mostra “Nenhum produto encontrado.” quando o filtro não '
                'acha nada. Vou compilar antes de pedir a revisão.',
            '',
          ).last,
        ] else ...[
          _said(
            'm1',
            'maestro',
            'mostra uma mensagem quando o filtro não acha nada, e cobre a rota '
                'de pedidos com teste.',
            _at(20, 19),
          ),
          ..._reply(
            'm2',
            'maestro',
            'Dividi em duas: o front faz o estado vazio e o back escreve o '
                'teste. O revisor olha as duas antes de eu te devolver.',
            _at(20, 20),
          ),
          _block('m4', 'conversation', {
            'from': _ref('maestro'),
            'peers': ['front', 'back'],
            'count': 2,
            'summary': '2 tarefas enviadas',
            'messages': [
              for (final to in const ['front', 'back'])
                {
                  'id': 'm4-$to',
                  'key': 'm4-$to',
                  'from': 'maestro',
                  'to': to,
                  'text': '',
                  'at': _at(20, 22, 29),
                },
            ],
          }),
          if (opened)
            _block('m5', 'preview', {
              'node': 'front',
              'tab': designPage,
              'at': _at(20, 22, 40),
            }),
        ],
        if (!steps) _doing('b1', 'back', '→', 'Leu rotas.ts'),
        if (calm) _doing('b2', 'front', r'$', 'npm run build'),
      ],
      asks: [
        if (!calm && !steps)
          {
            'id': 'p1',
            'agent': 'front',
            'tool': 'Bash',
            'summary': 'npm run build',
            'always': true,
            'opened_at': _ago(56),
          },
      ],
      queues: [
        {'id': 'fila', 'summary': '3 tarefas'},
      ],
    ),
    'chat/pagamentos': _chat(
      [_person(_gateway, asking)],
      [
        _said(
          'm1',
          'gateway',
          'liga o webhook de pagamento e testa de ponta a ponta.',
          _at(20, 12),
        ),
        ..._reply(
          'm2',
          'gateway',
          'O webhook valida a assinatura e grava o pedido. Falta um evento '
              'real.',
          _at(20, 19),
          [
            _block('m2', 'group', {
              'from': _ref('gateway'),
              'count': 6,
              'summary': 'Leu 4 arquivos e executou 2 comandos',
              'level': 'summary',
            }),
          ],
        ),
      ],
      asks: [
        if (!calm)
          {
            'id': 'p2',
            'agent': 'gateway',
            'tool': 'AskUserQuestion',
            'opened_at': _ago(252),
            'questions': [
              {
                'question': 'Qual ambiente uso para testar o webhook?',
                'options': ['Sandbox', 'Produção'],
                'details': [
                  'Evento de teste, sem cobrança',
                  'Cobra de verdade e estorna em seguida',
                ],
              },
            ],
          },
      ],
    ),
    'chat/vitrine': _chat(
      [_person(_layout, 'working')],
      [
        _said('m1', 'layout', 'ajusta a grade', _at(20, 22, 29)),
        _doing('b1', 'layout', r'$', 'npm test'),
      ],
    ),
    'chat/blog': _chat(
      [_person(_redatora, 'waiting')],
      _reply(
        'm1',
        'redatora',
        'O rascunho está em posts/vitrine.md',
        _at(20, 11),
      ),
    ),
    'file/loja/docs%2Fpedidos.md': fileNow(
      'docs/pedidos.md',
      text: designText(),
      writer: 'back',
    ),
    'file/loja/src%2Frotas.ts': fileNow(
      'src/rotas.ts',
      text: _routes,
      kind: 'read',
      by: 'revisor',
      ago: 190,
    ),
    'workbench/loja/usage': {
      ..._pill(r'US$ 1,46'),
      'panel': {
        'total': {'amount': r'US$ 1,46'},
        'agents': [
          _usageRow('maestro', 'Opus 5.5', r'US$ 0,52', 0.356, '41,2K'),
          _usageRow('front', 'Sonnet 5.5', r'US$ 0,38', 0.26, '52,7K'),
          _usageRow('back', 'Sonnet 5.5', r'US$ 0,31', 0.212, '44,0K'),
          _usageRow('revisor', 'Opus 5.5', r'US$ 0,25', 0.171, '14,1K'),
        ],
        'models': [
          _usageRow('Opus 5.5', null, r'US$ 0,77', 0.527, '55,3K'),
          _usageRow('Sonnet 5.5', null, r'US$ 0,69', 0.473, '96,7K'),
        ],
      },
    },
    'workbench/pagamentos/usage': _pill(r'US$ 0,72'),
    'workbench/vitrine/usage': _pill(r'US$ 0,40'),
    'workbench/blog/usage': _pill(r'US$ 0,18'),
    'workbench/loja/nodes': {
      'nodes': [
        _card(_maestro, [135, 0, 500, 262], 'awaiting', 'aguardando front'),
        _card(_front, [0, 350, 371, 262], asking, 'precisa de você'),
        _talking(
          _card(_back, [400, 350, 371, 262], 'working', 'trabalhando'),
          'loja/revisor',
        ),
        _card(_revisor, [135, 792, 500, 262], 'ready', 'pronto'),
      ],
      'links': [
        {'a': 'front', 'b': 'revisor', 'a_to_b': true},
        {'a': 'back', 'b': 'revisor', 'a_to_b': true},
      ],
    },
    'workbench/pagamentos/nodes': {
      'nodes': [
        _card(_gateway, [0, 0, 460, 320], asking, 'precisa de você'),
      ],
    },
    'workbench/vitrine/nodes': {
      'nodes': [
        _card(_layout, [0, 0, 460, 320], 'working', 'trabalhando'),
      ],
    },
    'workbench/blog/nodes': {
      'nodes': [
        _card(_redatora, [0, 0, 460, 320], 'waiting', 'terminou'),
      ],
    },
    'workbench/checkout/nodes': {
      'nodes': [
        _card(_caixa, [0, 0, 460, 320], 'dead', 'parado'),
      ],
    },
    'library': {
      'components': [
        for (final who in [
          _front,
          _back,
          _revisor,
          _gateway,
          _layout,
          _redatora,
        ])
          _component(who),
      ],
      'templates': [
        _template(
          'Time completo',
          const {
            _maestro: [500, 0],
            _front: [0, 556],
            _back: [1000, 556],
            _revisor: [500, 1000],
          },
          const [('front', 'revisor'), ('back', 'revisor')],
        ),
        _template(
          'Dupla de blog',
          const {
            _redatora: [0, 0],
            _revisor: [600, 0],
          },
          const [('redatora', 'revisor')],
        ),
        _template(
          'Pagamentos com servidor',
          const {
            _gateway: [0, 0],
          },
          const [('gateway', 'servidor')],
          shell: const [600, 0],
        ),
      ],
    },
    'skills/loja': {
      'library': [
        for (final MapEntry(key: name, value: (item, color)) in _skills.entries)
          {
            'name': name,
            'source': 'egeon',
            'global': name == 'estilo da casa' || name == 'commits',
            'description': 'Escreve o teste antes de mexer no código',
            'look': {'item': item, 'color': color},
          },
      ],
      'workbench': {'linked': <String>[]},
      'nodes': [
        _carries('maestro', const []),
        _carries('front', const [
          'interface',
          'acessibilidade',
          'estilo da casa',
        ]),
        _carries('back', const ['testes', 'migrações']),
        _carries('revisor', const ['revisão']),
      ],
    },
    'node/loja/maestro': _agent('Opus 5.5'),
    'node/loja/front': _agent('Sonnet 5.5'),
    'node/loja/fila': _queue('back', [
      {
        'id': 'q1',
        'text': 'Cobre a rota de pedidos com teste',
        'status': 'sent',
        'sent_to': 'back',
        'sent_at': _at(20, 21, 30),
      },
      for (final (i, text) in const [
        'Confere que o inválido não grava',
        'Troca o botão para “Ver produto”',
        'Revisa e sugere o commit',
      ].indexed)
        {'id': 'n$i', 'text': text, 'status': 'pending'},
      {
        'id': 'd1',
        'text': 'Lista o que falta na vitrine',
        'status': 'done',
        'sent_at': _at(20, 14),
      },
    ]),
    'screen/tela.front': {
      'kind': 'full',
      'cols': 120,
      'rows': 30,
      'cursor': {'row': 29, 'col': 0, 'shape': 'block'},
      'lines': [
        for (final (i, text) in const [
          '[ED] mensagem de loja/maestro',
          'Mostra uma mensagem quando o filtro não acha',
          'nada. Peça a revisão ao loja/revisor no fim.',
          '',
          '● Vou ver de onde vêm os itens antes de mudar',
          '  a tela.',
          '',
          '● O filtro só oferece categorias que existem',
          '  nos produtos.',
          '',
          '● Read(web/src/produtos.ts)',
          '  ⎿ 38 linhas',
          '● Read(web/src/Vitrine.tsx)',
          '  ⎿ 38 linhas',
          '● Update(web/src/Vitrine.tsx)',
          '  ⎿ 5 adições, 1 remoção',
          '',
          '● A vitrine mostra “Nenhum produto encontrado.”',
          '  quando o filtro não acha nada. Vou compilar',
          '  antes de pedir a revisão.',
          '',
          'Bash command',
          '  npm run build',
          '',
          'Do you want to proceed?',
          '❯ 1. Yes',
          "  2. Yes, and don't ask again",
          '  3. No',
        ].indexed)
          {
            'row': i,
            'spans': [
              if (text.isNotEmpty)
                {'col': 0, 'cells': text.length, 'text': text},
            ],
          },
      ],
    },
  });
  computer.replies.addAll({
    'processes': {
      'summary': '9 rodando, 1 órfão',
      'orphans': 1,
      'processes': [
        _process(1, null, 'node vite', orphan: true),
        for (final (i, who) in const [
          'maestro',
          'front',
          'back',
          'revisor',
        ].indexed)
          _process(10 + i, 'loja/$who', 'claude'),
        _process(20, 'loja/back', 'node --test'),
        _process(30, 'vitrine/layout', 'claude'),
        _process(31, 'vitrine/layout', 'npm test'),
      ],
    },
    'new_bench_info': {
      'suggested_branch': 'loja-2',
      'folder': '/Users/ana/projetos/loja',
      'here': 1,
      'base': 'main',
      'bases': ['main'],
      'repos': [
        {'name': 'loja', 'path': '/Users/ana/projetos/loja', 'branch': 'main'},
      ],
    },
    'component_form': {
      'template': {'name': '', 'kind': 'agent', 'agent': 'claude'},
      'cli': 'claude',
      'clis': [
        {'key': 'claude', 'name': 'Claude', 'command': 'claude'},
      ],
      'screen': {
        'template': {'name': '', 'kind': 'agent', 'agent': 'claude'},
        'fields': {'model': 'sonnet', 'effort': 'medium'},
        'models': [
          {'label': 'Sonnet 5.5', 'id': 'sonnet'},
        ],
        'efforts': ['low', 'medium', 'high'],
      },
    },
    'node_form': {
      'template': {'name': 'front', 'kind': 'agent', 'agent': 'claude'},
      'cli': 'claude',
      'screen': {
        'template': {'name': 'front', 'kind': 'agent', 'agent': 'claude'},
        'fields': {
          'prompt': 'Cuida da interface da loja em web/. Não mexe na API.',
          'rules':
              'Peça revisão ao revisor antes de dar por pronto.\n'
              'Pergunte antes de commitar.',
        },
      },
    },
    'templates': {'templates': computer.topics['library']!['templates']},
  });
  return computer;
}

/// [card] falou com [address] e ainda espera a resposta.
Map<String, Object?> _talking(Map<String, Object?> card, String address) => {
  ...card,
  'activity': {
    ...card['activity']! as Map<String, Object?>,
    'talking_to': [address],
  },
};
