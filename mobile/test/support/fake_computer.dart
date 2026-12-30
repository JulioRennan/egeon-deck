import 'dart:async';
import 'dart:convert';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/core/adapters/egeon_transport.dart';

/// Um computador de mentira do outro lado do canal: guarda o que o celular
/// mandou e responde "ok" a tudo, menos ao que estiver em [refusals].
class FakeComputer implements EgeonTransport, EgeonConnection {
  final _input = StreamController<List<int>>();
  final sent = <EgeonMessage>[];

  /// O motivo da recusa, por comando.
  final refusals = <String, String>{};

  /// O que a resposta de um comando leva a mais.
  final replies = <String, EgeonMessage>{};

  /// O que cada tópico manda a quem o assina.
  final topics = <String, EgeonMessage>{};

  late final client = EgeonSocketClient(this, upgrades: false)..start();

  Iterable<EgeonMessage> of(String cmd) => sent.where((m) => m['cmd'] == cmd);

  @override
  Future<EgeonConnection> open() async => this;

  @override
  Stream<List<int>> get input => _input.stream;

  @override
  void write(List<int> bytes) {
    for (final line in const LineSplitter().convert(utf8.decode(bytes))) {
      final message = jsonDecode(line) as EgeonMessage;
      sent.add(message);
      final cmd = message['cmd']! as String;
      final no = refusals[cmd];
      say({
        're': message['id'],
        'ok': no == null,
        'error': ?no,
        ...?replies[cmd],
      });
      if (cmd != 'subscribe') continue;
      if (topics[message['topic']] case final state?) {
        say({'topic': message['topic'], ...state});
      }
    }
  }

  void say(EgeonMessage message) =>
      _input.add(utf8.encode('${jsonEncode(message)}\n'));

  /// A conversa inteira de [bench].
  void chat(
    String bench, {
    List<EgeonMessage> blocks = const [],
    List<EgeonMessage> people = const [],
    List<EgeonMessage> permissions = const [],
    List<EgeonMessage> queues = const [],
    int rev = 1,
  }) => say({
    'topic': 'chat/$bench',
    'workbench': bench,
    'rev': rev,
    'ops': [
      {'op': 'reset', 'blocks': blocks},
      {'op': 'participants', 'list': people},
      {'op': 'queues', 'list': queues},
      {'op': 'permissions', 'list': permissions},
    ],
  });

  @override
  Future<void> close() async {
    if (!_input.isClosed) unawaited(_input.close());
  }
}

EgeonMessage person(
  String id, {
  String activity = 'ready',
  bool maestro = false,
  String? name,
}) => {
  'id': id,
  'address': 'Loja/$id',
  'is_agent': true,
  'activity': activity,
  'screen': 'w1.$id',
  'status': '',
  'maestro': maestro,
  'name': ?name,
};

EgeonMessage _who(String id) => {
  'id': id,
  'address': 'Loja/$id',
  'is_agent': true,
};

EgeonMessage prompt(String key, String to, String text) => {
  'id': key,
  'message_key': key,
  'kind': 'prompt',
  'to': _who(to),
  'text': text,
  'at': '2026-12-29T12:00:00Z',
  'first': true,
  'last': true,
};

EgeonMessage prose(String key, String from, String text) => {
  'id': key,
  'message_key': key,
  'kind': 'prose',
  'from': _who(from),
  'blocks': [
    {
      'kind': 'paragraph',
      'spans': [
        {'kind': 'text', 'text': text},
      ],
    },
  ],
  'first': true,
  'last': true,
};
