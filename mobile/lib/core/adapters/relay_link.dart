import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/entities/pairing_code.dart';
import '../domain/errors/remote_trouble.dart';
import '../domain/repository/device_vault.dart';
import 'noise.dart';
import 'relay_proof.dart';

/// Uma conversa cifrada com o computador, emendada pelo relay: o WebSocket, a
/// prova ao relay, o aperto de mão e a apresentação das duas pontas.
class RelayLink {
  RelayLink._(this._socket, this._incoming, this._tunnel, this.computer);

  static const version = 1;

  /// O teto de uma mensagem do Noise, menos a autenticação.
  static const _maxPlain = 65535 - 16;
  static const _patience = Duration(seconds: 15);

  final WebSocket _socket;
  final StreamIterator<Object?> _incoming;
  final NoiseTunnel _tunnel;

  /// O nome que o computador disse ter agora.
  final String computer;

  /// Lança [RemoteTrouble]. Com [code], é um pareamento.
  static Future<RelayLink> dial({
    required String relay,
    required String room,
    required String key,
    required DeviceKeys keys,
    required String deviceName,
    PairingCode? code,
  }) async {
    final WebSocket socket;
    try {
      socket = await WebSocket.connect(
        '$relay/v1/visit/$room',
      ).timeout(_patience);
    } on Object {
      throw RemoteTrouble.offline;
    }
    // Sem resposta a um ping, a conexão está morta: o socket se fecha.
    socket.pingInterval = const Duration(seconds: 25);
    final incoming = StreamIterator<Object?>(socket);
    try {
      return await _greet(
        socket,
        incoming,
        room,
        key,
        keys,
        deviceName,
        code,
      ).timeout(_patience, onTimeout: () => throw RemoteTrouble.away);
    } on NoiseBroken {
      unawaited(socket.close());
      throw RemoteTrouble.impostor;
    } on RemoteTrouble {
      unawaited(socket.close());
      rethrow;
    } on Object {
      unawaited(socket.close());
      throw RemoteTrouble.offline;
    }
  }

  static Future<RelayLink> _greet(
    WebSocket socket,
    StreamIterator<Object?> incoming,
    String room,
    String key,
    DeviceKeys keys,
    String deviceName,
    PairingCode? code,
  ) async {
    Future<T> next<T>() async {
      while (await incoming.moveNext()) {
        if (incoming.current case final T message) return message;
      }
      throw troubleOf(socket.closeCode, pairing: code != null);
    }

    final asked = jsonDecode(await next<String>()) as Map<String, Object?>;
    final device = await identityPublic(keys.identity);
    final secret = code == null ? null : decodeKey(code.secret);
    socket.add(
      jsonEncode({
        'device': device,
        'signature': await proveVisit(
          keys.identity,
          room,
          asked['challenge']! as String,
        ),
        if (secret != null) 'ticket': await ticketOf(secret),
      }),
    );
    final prologue = remotePrologue(room, device);
    final remote = decodeKey(key);
    final handshake = secret == null
        ? await NoiseHandshake.session(
            private: keys.noise,
            remote: remote,
            prologue: prologue,
          )
        : await NoiseHandshake.pairing(
            private: keys.noise,
            remote: remote,
            prologue: prologue,
            secret: secret,
          );
    socket.add(await handshake.first());
    final tunnel = await handshake.finish(
      Uint8List.fromList(await next<List<int>>()),
    );
    socket.add(
      tunnel.up.seal(
        utf8.encode(
          jsonEncode({
            'version': version,
            'name': deviceName,
            'unit': keys.unit,
          }),
        ),
      ),
    );
    final hello = tunnel.down.open(Uint8List.fromList(await next<List<int>>()));
    final said = jsonDecode(utf8.decode(hello)) as Object?;
    if (said case {'version': version, 'name': final String name}) {
      return RelayLink._(socket, incoming, tunnel, name);
    }
    throw RemoteTrouble.outdated;
  }

  /// A próxima mensagem aberta; nula no fim da conversa. Lança [NoiseBroken] se
  /// alguém mexeu nela.
  Future<Uint8List?> next() async {
    while (await _incoming.moveNext()) {
      if (_incoming.current case final List<int> sealed) {
        return _tunnel.down.open(Uint8List.fromList(sealed));
      }
    }
    return null;
  }

  void send(List<int> plain) {
    for (var at = 0; at < plain.length; at += _maxPlain) {
      final end = at + _maxPlain;
      _socket.add(
        _tunnel.up.seal(
          plain.sublist(at, end < plain.length ? end : plain.length),
        ),
      );
    }
  }

  /// Por que acabou, quando foi o relay que fechou.
  int? get closeCode => _socket.closeCode;

  Future<void> close() async => _socket.close();

  /// Os códigos de `egeon_relay_protocol::close`.
  static RemoteTrouble troubleOf(int? code, {bool pairing = false}) =>
      switch (code) {
        4401 => pairing ? RemoteTrouble.codeRefused : RemoteTrouble.revoked,
        4404 => RemoteTrouble.away,
        4429 => RemoteTrouble.crowded,
        4430 => RemoteTrouble.dailyLimit,
        4431 => RemoteTrouble.relayFull,
        4432 => RemoteTrouble.tooManyTries,
        _ => RemoteTrouble.offline,
      };
}
