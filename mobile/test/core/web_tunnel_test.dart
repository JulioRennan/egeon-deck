import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:egeon_mobile/core/adapters/relay_transport.dart';
import 'package:egeon_mobile/core/adapters/web_tunnel.dart';
import 'package:flutter_test/flutter_test.dart';

/// O outro lado do canal: guarda os quadros que o túnel mandou.
class _Line implements RelayTransport {
  @override
  void Function(Uint8List frame)? onFrame;
  @override
  void Function()? onDrop;
  final sent = <({int kind, int id, List<int> body})>[];

  var up = true;

  @override
  bool sendFrame(Uint8List frame) {
    if (!up) return false;
    expect(frame[0], 0);
    sent.add((
      kind: frame[1],
      id: ByteData.sublistView(frame).getUint32(2),
      body: frame.sublist(6),
    ));
    return true;
  }

  void answer(int kind, int id, [List<int> body = const []]) {
    final frame = Uint8List(6 + body.length)..[1] = kind;
    ByteData.sublistView(frame).setUint32(2, id);
    frame.setRange(6, frame.length, body);
    onFrame!(frame);
  }

  Iterable<({int kind, int id, List<int> body})> of(int kind) =>
      sent.where((f) => f.kind == kind);

  String data(int id) =>
      utf8.decode([for (final f in of(3).where((f) => f.id == id)) ...f.body]);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  expect(done(), isTrue);
}

void main() {
  late _Line line;
  late WebTunnel tunnel;
  late WebProxy proxy;

  setUp(() async {
    line = _Line();
    tunnel = WebTunnel(line)..reaching = true;
    proxy = await tunnel.listen();
  });

  Future<(Socket, BytesBuilder, Future<void>)> connect(String request) async {
    final socket = await Socket.connect('127.0.0.1', proxy.port);
    addTearDown(socket.destroy);
    final got = BytesBuilder();
    final ended = socket.listen(got.add, onError: (_) {}).asFuture<void>();
    socket.write(request);
    return (socket, got, ended.then((_) {}, onError: (_) {}));
  }

  String pass([String? password]) =>
      'Proxy-Authorization: Basic '
      '${base64Encode(utf8.encode('egeon:${password ?? proxy.password}'))}\r\n';

  String tunnelTo(int port) =>
      'CONNECT localhost:$port HTTP/1.1\r\n${pass()}\r\n';

  test('sem a senha certa ninguém passa', () async {
    for (final header in ['', pass('outra')]) {
      final (_, got, ended) = await connect(
        'CONNECT localhost:5173 HTTP/1.1\r\n$header\r\n',
      );
      await ended;
      expect(utf8.decode(got.toBytes()), startsWith('HTTP/1.1 407 '));
    }
    expect(line.sent, isEmpty);
  });

  test('sem página do computador à vista, nem com a senha', () async {
    tunnel.reaching = false;
    final (_, got, ended) = await connect(tunnelTo(5173));
    await ended;
    expect(got.isEmpty, isTrue);
    expect(line.sent, isEmpty);
  });

  test('uma conexão vai e volta, com o crédito do que a página leu', () async {
    final (socket, got, ended) = await connect('${tunnelTo(5173)}oi');
    await _until(() => line.of(3).isNotEmpty);
    final open = line.of(1).single;
    expect(open.body, [5173 >> 8, 5173 & 0xff]);
    expect(line.data(open.id), 'oi');
    socket.write(' de novo');
    await _until(() => line.data(open.id) == 'oi de novo');

    final packed = ZLibEncoder(raw: true).convert(utf8.encode('y' * 5000));
    line
      ..answer(2, open.id, [0])
      ..answer(3, open.id, utf8.encode('x'))
      ..answer(4, open.id, packed)
      ..answer(5, open.id);
    await ended;
    expect(utf8.decode(got.toBytes()), 'HTTP/1.1 200 OK\r\n\r\nx${'y' * 5000}');
    int credit(int id) => line
        .of(6)
        .where((f) => f.id == id)
        .fold(
          0,
          (sum, f) =>
              sum +
              ByteData.sublistView(Uint8List.fromList(f.body)).getUint32(0),
        );
    expect(credit(0), 1 + packed.length);
  });

  test('o pedido inteiro do Android chega como o servidor o espera', () async {
    await connect(
      'POST http://localhost:3000/api?a=1 HTTP/1.1\r\n'
      'Host: localhost:3000\r\n${pass()}'
      'Proxy-Connection: keep-alive\r\nContent-Length: 2\r\n\r\nok',
    );
    await _until(() => line.of(3).length == 2);
    expect(line.of(1).single.body, [3000 >> 8, 3000 & 0xff]);
    expect(
      line.data(line.of(1).single.id),
      'POST /api?a=1 HTTP/1.1\r\nHost: localhost:3000\r\n'
      'Content-Length: 2\r\nConnection: close\r\n\r\nok',
    );
  });

  test('o nome que o iPhone usa por dentro não chega ao servidor', () async {
    final (socket, got, ended) = await connect(
      'CONNECT egeon.localhost:3000 HTTP/1.1\r\n${pass()}\r\n',
    );
    await _until(() => line.of(1).isNotEmpty);
    final id = line.of(1).single.id;
    socket.write('POST /api HTTP/1.1\r\nHost: egeon.local');
    await _until(() => got.isNotEmpty);
    socket.write(
      'host:3000\r\nOrigin: http://egeon.localhost:5173\r\n'
      'Connection: keep-alive\r\nX-Nota: egeon.localhost\r\n\r\nHost: egeon.localhost',
    );
    await _until(() => line.data(id).endsWith('Host: egeon.localhost'));
    expect(
      line.data(id),
      'POST /api HTTP/1.1\r\nHost: localhost:3000\r\n'
      'Origin: http://localhost:5173\r\nX-Nota: egeon.localhost\r\n'
      'Connection: close\r\n\r\nHost: egeon.localhost',
    );
    line
      ..answer(
        3,
        id,
        utf8.encode('HTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200 O'),
      )
      ..answer(
        3,
        id,
        utf8.encode(
          'K\r\nAccess-Control-Allow-Origin: http://localhost:5173\r\n'
          'Location: http://127.0.0.1:5173/a\r\n\r\nhttp://localhost',
        ),
      )
      ..answer(5, id);
    await ended;
    expect(
      utf8.decode(got.toBytes()),
      'HTTP/1.1 200 OK\r\n\r\nHTTP/1.1 100 Continue\r\n\r\nHTTP/1.1 200 OK\r\n'
      'Access-Control-Allow-Origin: http://egeon.localhost:5173\r\n'
      'Location: http://egeon.localhost:5173/a\r\nConnection: close\r\n\r\n'
      'http://localhost',
    );
  });

  test('WebSocket e TLS passam inteiros', () async {
    const head =
        'GET / HTTP/1.1\r\nConnection: Upgrade\r\nUpgrade: websocket\r\n\r\n';
    for (final sent in [head, '\x16\x03\x01 egeon.localhost']) {
      line.sent.clear();
      final (socket, _, _) = await connect(
        'CONNECT egeon.localhost:3000 HTTP/1.1\r\n${pass()}\r\n',
      );
      socket.write(sent);
      await _until(() => line.of(3).isNotEmpty);
      expect(line.data(line.of(1).single.id), sent);
    }
  });

  test('recusada, a conexão se fecha; na queda, todas', () async {
    final (_, _, refused) = await connect(tunnelTo(5000));
    await _until(() => line.of(1).length == 1);
    line.answer(2, line.of(1).single.id, [1]);
    await refused;

    final (_, _, dropped) = await connect(tunnelTo(5173));
    await _until(() => line.of(1).length == 2);
    line.onDrop!();
    await dropped;
  });

  test('sem conexão com o computador, o pedido cai na hora', () async {
    line.up = false;
    final (_, got, ended) = await connect(tunnelTo(5173));
    await ended;
    expect(got.isEmpty, isTrue);
  });

  test('fechar a página fecha o que ela tinha aberto', () async {
    final (_, _, ended) = await connect(tunnelTo(5173));
    await _until(() => line.of(1).isNotEmpty);
    tunnel.reaching = false;
    await ended;
    expect(line.of(5).single.id, line.of(1).single.id);
  });

  test('quem manda demais espera o computador ler', () async {
    final (socket, _, _) = await connect(tunnelTo(5173));
    await _until(() => line.of(1).isNotEmpty);
    final id = line.of(1).single.id;
    int sent() => line.of(3).fold(0, (sum, f) => sum + f.body.length);
    socket.add(Uint8List(3 << 20));
    await _until(() => sent() >= 256 << 10);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final stopped = sent();
    expect(stopped, lessThan(1 << 20));
    line.answer(6, id, Uint8List(4)..buffer.asByteData().setUint32(0, 8 << 20));
    await _until(() => sent() == 3 << 20);
  });

  test('escutar de novo mantém a porta e a senha', () async {
    expect(await tunnel.listen(), proxy);
    await connect(tunnelTo(5173));
    await _until(() => line.of(1).isNotEmpty);
  });
}
