import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'relay_transport.dart';

/// Os tipos de quadro, como em `features/remote/web.rs`, no core.
abstract final class _Kind {
  static const open = 1;
  static const opened = 2;
  static const data = 3;
  static const packed = 4;
  static const close = 5;
  static const credit = 6;
}

typedef WebProxy = ({int port, String password});

/// O proxy que a página da prévia usa para o `localhost`: cada conexão dela
/// vira um fluxo no canal cifrado e sai do outro lado, no computador (decisão
/// 165). Só escuta neste aparelho, pede senha e só atende com [reaching].
class WebTunnel {
  WebTunnel(this._transport) {
    _transport
      ..onFrame = receive
      ..onDrop = _drop;
  }

  static const _head = 6;
  static const _chunk = 48 << 10;

  /// Os cabeçalhos que são da conversa entre a página e o proxy.
  static final _hop = RegExp(
    '^(proxy-authorization|proxy-connection|connection|keep-alive):',
    caseSensitive: false,
  );

  final RelayTransport _transport;
  final String _password = [
    for (var i = 0; i < 4; i++)
      Random.secure().nextInt(1 << 32).toRadixString(16).padLeft(8, '0'),
  ].join();
  final _streams = <int, _Stream>{};
  ServerSocket? _server;
  var _next = 1;

  /// A página à vista é do computador, e ele abriu as portas para ela.
  bool get reaching => _reaching;
  var _reaching = false;
  set reaching(bool on) {
    _reaching = on;
    if (!on) _drop();
  }

  /// Escuta, de preferência na mesma porta de antes: o iPhone desfaz a escuta
  /// de um app que ficou em segundo plano, e não conta.
  Future<WebProxy> listen() async {
    final before = _server;
    await before?.close();
    final address = InternetAddress.loopbackIPv4;
    ServerSocket server;
    try {
      server = await ServerSocket.bind(address, before?.port ?? 0);
    } on SocketException {
      server = await ServerSocket.bind(address, 0);
    }
    _server = server;
    server.listen(_serve, onError: (Object _) {});
    return (port: server.port, password: _password);
  }

  bool _send(int kind, int id, [List<int> body = const []]) {
    final frame = Uint8List(_head + body.length);
    frame[1] = kind;
    ByteData.sublistView(frame).setUint32(2, id);
    frame.setRange(_head, frame.length, body);
    return _transport.sendFrame(frame);
  }

  void _credit(int id, int size) => _send(
    _Kind.credit,
    id,
    Uint8List(4)..buffer.asByteData().setUint32(0, size),
  );

  void _drop() {
    final streams = _streams.values.toList();
    _streams.clear();
    for (final stream in streams) {
      _send(_Kind.close, stream.id);
      stream.drop();
    }
  }

  void _serve(Socket socket) {
    socket.setOption(SocketOption.tcpNoDelay, true);
    // Quem escreve num socket que a página já fechou recebe o erro por aqui.
    unawaited(socket.done.then((_) {}, onError: (Object _) {}));
    final head = BytesBuilder();
    late final StreamSubscription<Uint8List> input;
    _Stream? stream;
    void gone() {
      if (stream case final stream?) {
        if (_streams.remove(stream.id) != null) _send(_Kind.close, stream.id);
        stream.drop();
      }
      socket.destroy();
    }

    input = socket.listen(
      (chunk) {
        if (stream case final stream?) return stream.up(chunk);
        head.add(chunk);
        final bytes = head.toBytes();
        final end = _endOfHead(bytes);
        if (end == null) {
          if (bytes.length > 64 << 10) gone();
          return;
        }
        final asked = _Asked.parse(latin1.decode(bytes.sublist(0, end)));
        if (asked == null || !_reaching) return gone();
        if (!asked.knows(_password)) {
          socket.write(
            'HTTP/1.1 407 Proxy Authentication Required\r\n'
            'Proxy-Authenticate: Basic realm="egeon"\r\n'
            'Content-Length: 0\r\nConnection: close\r\n\r\n',
          );
          unawaited(socket.close().then((_) {}, onError: (Object _) {}));
          return;
        }
        final it = stream = _Stream(
          _next++,
          socket,
          input,
          this,
          asked.renamed ? _Renaming() : null,
        );
        _streams[it.id] = it;
        // Sem conexão com o computador a página tem de saber já: um pedido
        // pendurado prende uma das poucas conexões que ela pode abrir.
        if (!_send(_Kind.open, it.id, [asked.port >> 8, asked.port & 0xff])) {
          return gone();
        }
        if (asked.tunnel) {
          // Sem esperar o computador conectar: poupa uma ida e volta a cada
          // conexão. Se ele não conectar, ela só se fecha.
          socket.write('HTTP/1.1 200 OK\r\n\r\n');
        } else {
          it.up(asked.forward(_hop));
        }
        if (bytes.length > end) it.up(Uint8List.sublistView(bytes, end));
      },
      onDone: gone,
      onError: (Object _) => gone(),
      cancelOnError: true,
    );
  }

  /// Onde o corpo começa; nulo se o cabeçalho ainda não chegou inteiro.
  static int? _endOfHead(Uint8List bytes) {
    for (var i = 0; i + 3 < bytes.length; i++) {
      if (bytes[i] == 13 &&
          bytes[i + 1] == 10 &&
          bytes[i + 2] == 13 &&
          bytes[i + 3] == 10) {
        return i + 4;
      }
    }
    return null;
  }

  /// Um quadro do computador.
  void receive(Uint8List frame) {
    if (frame.length < _head) return;
    final id = ByteData.sublistView(frame).getUint32(2);
    final body = Uint8List.sublistView(frame, _head);
    final stream = _streams[id];
    switch (frame[1]) {
      case _Kind.opened when body.isNotEmpty && body[0] != 0:
        _streams.remove(id);
        stream?.drop();
      case _Kind.data || _Kind.packed:
        // Já saiu da fila que a conversa divide: o total volta na hora, e o do
        // fluxo só quando a página ler.
        _credit(0, body.length);
        stream?.down(
          frame[1] == _Kind.data
              ? body
              : Uint8List.fromList(ZLibDecoder(raw: true).convert(body)),
        );
      case _Kind.close:
        _streams.remove(id);
        stream?.finish();
      case _Kind.credit when body.length == 4:
        stream?.credit(ByteData.sublistView(body).getUint32(0));
    }
  }
}

/// O que a página pediu ao proxy.
class _Asked {
  const _Asked(this.verb, this.target, this.port, this.lines);

  static _Asked? parse(String head) {
    final lines = head.trimRight().split('\r\n');
    final parts = lines.first.split(' ');
    if (parts.length != 3) return null;
    final [verb, target, _] = parts;
    final uri = Uri.tryParse(verb == 'CONNECT' ? 'http://$target' : target);
    if (uri == null || uri.host.isEmpty || !uri.isScheme('http')) return null;
    return _Asked(verb, target, uri.port, lines.sublist(1));
  }

  final String verb;
  final String target;
  final int port;
  final List<String> lines;

  bool get tunnel => verb == 'CONNECT';

  bool get renamed => tunnel && target.startsWith('${_Renaming.alias}:');

  bool knows(String password) {
    final right = base64Encode(utf8.encode('egeon:$password'));
    return lines.any(
      (line) =>
          line.toLowerCase().startsWith('proxy-authorization:') &&
          line.split(' ').last == right,
    );
  }

  /// O Android não abre túnel para `http`: manda o pedido com o endereço
  /// inteiro. Vai um por conexão, já na forma que o servidor espera.
  Uint8List forward(RegExp hop) {
    final slash = target.indexOf('/', 'http://'.length);
    return latin1.encode(
      [
        '$verb ${slash < 0 ? '/' : target.substring(slash)} HTTP/1.1',
        for (final line in lines)
          if (!hop.hasMatch(line)) line,
        'Connection: close\r\n\r\n',
      ].join('\r\n'),
    );
  }
}

/// No iPhone a página chama o computador de [alias], porque o WebKit não manda
/// `localhost` ao proxy (`WebPages.swift`). O servidor não pode perceber: ele
/// recusaria o nome no `Host` e no CORS. Vai um pedido por conexão, e assim só
/// o primeiro cabeçalho de cada lado precisa ser lido.
class _Renaming {
  static const alias = 'egeon.localhost';
  static final _asks = RegExp('^(host|origin|referer):', caseSensitive: false);
  static final _says = RegExp(
    '^(access-control-allow-origin|location|content-security-policy):',
    caseSensitive: false,
  );
  static final _plain = RegExp(
    r'(?<![\w.-])(localhost|127\.0\.0\.1)(?![\w.-])',
    caseSensitive: false,
  );
  static final _connection = RegExp('^connection:', caseSensitive: false);

  /// Nulos depois que o cabeçalho passou.
  BytesBuilder? _asked = BytesBuilder();
  BytesBuilder? _said = BytesBuilder();

  Uint8List up(Uint8List bytes) {
    final head = _asked;
    if (head == null) return bytes;
    // Começo de TLS: vai fechado, e nada aqui o lê.
    if (head.isEmpty && bytes.isNotEmpty && bytes[0] == 0x16) {
      _asked = _said = null;
      return bytes;
    }
    return _pass(head, bytes, () => _asked = null, (line) {
      return _asks.hasMatch(line) ? line.replaceAll(alias, 'localhost') : line;
    });
  }

  Uint8List down(Uint8List bytes) {
    final head = _said;
    if (head == null) return bytes;
    return _pass(head, bytes, () => _said = null, (line) {
      return _says.hasMatch(line) ? line.replaceAll(_plain, alias) : line;
    });
  }

  static Uint8List _pass(
    BytesBuilder head,
    Uint8List bytes,
    void Function() done,
    String Function(String line) rename,
  ) {
    head.add(bytes);
    final all = head.toBytes();
    final end = WebTunnel._endOfHead(all);
    if (end == null) {
      if (all.length <= 64 << 10) return Uint8List(0);
      done();
      return all;
    }
    final lines = latin1.decode(all.sublist(0, end - 4)).split('\r\n');
    // `100 Continue` e afins: a resposta mesmo ainda vem.
    final early = RegExp(r'^HTTP/\S+ 1(?!01)\d\d').hasMatch(lines.first);
    if (early) {
      head.clear();
      final rest = Uint8List.sublistView(all, end);
      return Uint8List.fromList([
        ...all.sublist(0, end),
        if (rest.isNotEmpty) ..._pass(head, rest, done, rename),
      ]);
    }
    done();
    final upgrade = lines.any(
      (line) =>
          _connection.hasMatch(line) && line.toLowerCase().contains('upgrade'),
    );
    final out = [
      lines.first,
      for (final line in lines.skip(1))
        if (upgrade || !_connection.hasMatch(line)) rename(line),
      if (!upgrade) 'Connection: close',
      '\r\n',
    ].join('\r\n');
    return Uint8List.fromList([...latin1.encode(out), ...all.sublist(end)]);
  }
}

/// Uma conexão da página, de um lado, e o fluxo dela no canal, do outro.
class _Stream {
  _Stream(this.id, this._socket, this._input, this._tunnel, this._names);

  /// O que pode ir sem o servidor do computador ter lido.
  static const _window = 256 << 10;

  final int id;
  final Socket _socket;
  final StreamSubscription<Uint8List> _input;
  final WebTunnel _tunnel;
  final _Renaming? _names;

  /// O que falta escrever, e quanto disso o computador conta.
  final _queue = Queue<(Uint8List, int)>();
  var _left = _window;
  var _writing = false;
  var _ended = false;
  var _dropped = false;

  void up(Uint8List read) {
    final bytes = _names?.up(read) ?? read;
    for (var at = 0; at < bytes.length; at += WebTunnel._chunk) {
      final end = min(bytes.length, at + WebTunnel._chunk);
      _tunnel._send(_Kind.data, id, Uint8List.sublistView(bytes, at, end));
    }
    _left -= bytes.length;
    if (_left <= 0 && !_input.isPaused) _input.pause();
  }

  void credit(int size) {
    _left += size;
    if (_left > 0 && _input.isPaused) _input.resume();
  }

  void down(Uint8List bytes) {
    _queue.add((_names?.down(bytes) ?? bytes, bytes.length));
    unawaited(_write());
  }

  Future<void> _write() async {
    if (_writing) return;
    _writing = true;
    try {
      while (_queue.isNotEmpty && !_dropped) {
        final (bytes, size) = _queue.removeFirst();
        _socket.add(bytes);
        await _socket.flush();
        if (!_ended) _tunnel._credit(id, size);
      }
      if (_ended && !_dropped) await _socket.close();
    } on Object {
      // A página largou a conexão; o `onDone` dela cuida do resto.
      _dropped = true;
    } finally {
      _writing = false;
    }
  }

  /// O computador acabou: o que falta ainda vai à página.
  void finish() {
    _ended = true;
    unawaited(_write());
  }

  void drop() {
    _dropped = true;
    _socket.destroy();
  }
}
