import 'dart:async';
import 'dart:convert';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:egeon_client/core/adapters/egeon_transport.dart';
import 'package:flutter_test/flutter_test.dart';

class _Line implements EgeonConnection {
  final _input = StreamController<List<int>>();
  final sent = <EgeonMessage>[];

  @override
  Stream<List<int>> get input => _input.stream;

  @override
  void write(List<int> bytes) {
    for (final line in const LineSplitter().convert(utf8.decode(bytes))) {
      sent.add(jsonDecode(line) as EgeonMessage);
    }
  }

  void say(EgeonMessage message) =>
      _input.add(utf8.encode('${jsonEncode(message)}\n'));

  Future<void> drop() async => unawaited(_input.close());

  @override
  Future<void> close() async {
    if (!_input.isClosed) unawaited(_input.close());
  }
}

class _Lines implements EgeonTransport {
  final all = <_Line>[];

  @override
  Future<EgeonConnection> open() async {
    all.add(_Line());
    return all.last;
  }
}

/// A rede do celular cai no meio do envio (decisão 138).
void main() {
  late _Lines lines;
  late EgeonSocketClient client;

  setUp(() async {
    lines = _Lines();
    client = EgeonSocketClient(
      lines,
      retryDelay: Duration.zero,
      upgrades: false,
      resends: const {'chat_send'},
    )..start();
    await client.whenConnected;
  });
  tearDown(() => client.dispose());

  Future<void> fall() async {
    final before = lines.all.length;
    await lines.all.last.drop();
    while (lines.all.length == before || client.link != EgeonLink.connected) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
  }

  test('o que não teve resposta vai de novo, com a mesma marca', () async {
    final reply = client.request('chat_send', {'text': 'oi'});
    final first = lines.all.last.sent.single;
    expect(first['once'], hasLength(32));
    await fall();
    expect(lines.all.last.sent.single, first);
    lines.all.last.say({'re': first['id'], 'ok': true});
    expect((await reply)['ok'], isTrue);
    await fall();
    expect(lines.all.last.sent, isEmpty);
  });

  test('o que não se pode repetir falha na queda', () async {
    final reply = client.request('key', {'key': 'enter'});
    expect(lines.all.last.sent.single.containsKey('once'), isFalse);
    final failed = expectLater(reply, throwsA(isA<EgeonDisconnected>()));
    await fall();
    await failed;
    expect(lines.all.last.sent, isEmpty);
  });

  test('duas mensagens iguais levam marcas diferentes', () {
    unawaited(
      client
          .request('chat_send', {'text': 'oi'})
          .catchError((_) => <String, Object?>{}),
    );
    unawaited(
      client
          .request('chat_send', {'text': 'oi'})
          .catchError((_) => <String, Object?>{}),
    );
    final [a, b] = lines.all.last.sent;
    expect(a['once'], isNot(b['once']));
  });
}
