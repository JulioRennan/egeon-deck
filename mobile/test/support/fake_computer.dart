import 'dart:async';
import 'dart:convert';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/core/adapters/egeon_transport.dart';

import 'public_catalog.dart';

/// Um computador de mentira do outro lado do canal: guarda o que o celular
/// mandou e responde "ok" a tudo, menos ao que estiver em [refusals] e ao que
/// o de verdade não deixa um celular pedir.
class FakeComputer implements EgeonTransport, EgeonConnection {
  final _input = StreamController<List<int>>();
  final sent = <EgeonMessage>[];

  /// O que se pediu e é só da janela do computador. Todo teste termina com isto
  /// vazio.
  static final forbidden = <String>[];

  /// O motivo da recusa, por comando.
  final refusals = <String, String>{};

  /// O que a resposta de um comando leva a mais.
  final replies = <String, EgeonMessage>{};

  /// O que muda no computador com um comando aceito; ele o conta antes de
  /// responder.
  final news = <String, void Function(EgeonMessage asked)>{};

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
      final internal = PublicCatalog.refusal(message);
      if (internal != null) forbidden.add(internal);
      final no = internal == null
          ? refusals[cmd]
          : '`$internal` é interno: só a janela do app usa';
      if (no == null) news[cmd]?.call(message);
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

EgeonMessage prompt(String key, String to, String text, {String? waits}) => {
  'id': key,
  'message_key': key,
  'kind': 'prompt',
  'waits': ?waits,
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
