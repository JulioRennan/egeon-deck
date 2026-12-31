import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:egeon_client/core/adapters/egeon_transport.dart';

import '../domain/entities/paired_computer.dart';
import '../domain/errors/remote_trouble.dart';
import '../domain/repository/device_vault.dart';
import 'noise.dart';
import 'relay_link.dart';

/// A conexão do cliente do Egeon pelo relay. Quem reconecta é o cliente; aqui
/// se segura a porta enquanto não é hora de tentar (sem computador pareado, app
/// bloqueado, acesso revogado) e se diz por que caiu.
class RelayTransport implements EgeonTransport {
  RelayTransport(this._vault, {required this.deviceName});

  final DeviceVault _vault;
  final String deviceName;

  final _troubles = StreamController<RemoteTrouble>.broadcast();
  final _names = StreamController<String>.broadcast();
  PairedComputer? _computer;
  Completer<void>? _door = Completer<void>();
  RelayLink? _link;

  /// Os quadros das páginas do computador, que dividem o canal com a conversa, e
  /// o fim da conexão em que vinham (decisão 153).
  void Function(Uint8List frame)? onFrame;
  void Function()? onDrop;

  /// Cada queda ou recusa, na hora em que acontece.
  Stream<RemoteTrouble> get troubles => _troubles.stream;

  /// O nome do computador, a cada conexão: ele pode ter mudado.
  Stream<String> get names => _names.stream;

  /// Passa a falar com [computer] e abre a porta.
  void use(PairedComputer computer) {
    _computer = computer;
    resume();
  }

  /// Falso, não há conexão para levá-lo.
  bool sendFrame(Uint8List frame) {
    final link = _link;
    link?.send(frame);
    return link != null;
  }

  void resume() {
    if (_computer == null) return;
    _door?.complete();
    _door = null;
  }

  /// Desliga e não tenta mais até [resume].
  void pause() {
    _door ??= Completer<void>();
    unawaited(_link?.close());
  }

  void forget() {
    _computer = null;
    pause();
  }

  /// A espera entre tentativas: dobra de 1 a 30 s, com sorteio para os
  /// celulares não voltarem todos juntos quando um relay reinicia.
  static Duration backoff(int failures, [Random? random]) {
    final ceiling = min(30000, 1000 << min(failures, 5));
    final spread = (random ?? Random()).nextInt(ceiling ~/ 2 + 1);
    return Duration(milliseconds: max(1000, ceiling - spread));
  }

  @override
  Future<EgeonConnection> open() async {
    // Fechada de novo enquanto se esperava: espera outra vez.
    for (var door = _door; door != null; door = _door) {
      await door.future;
    }
    final computer = _computer!;
    try {
      final link = await RelayLink.dial(
        relay: computer.relay,
        room: computer.room,
        key: computer.key,
        keys: await _vault.keys(),
        deviceName: deviceName,
      );
      if (_door != null || _computer != computer) {
        await link.close();
        throw RemoteTrouble.dismissed;
      }
      _link = link;
      _names.add(link.computer);
      return _RelayConnection(
        link,
        _ended,
        (plain) => onFrame?.call(plain),
        () {
          if (_link == link) _link = null;
          onDrop?.call();
        },
      );
    } on RemoteTrouble catch (trouble) {
      if (_door == null) _ended(trouble);
      rethrow;
    }
  }

  void _ended(RemoteTrouble trouble) {
    // Pausa pedida por este lado não é problema para contar.
    if (_door != null) return;
    if (trouble.isFinal) _door = Completer<void>();
    _troubles.add(trouble);
  }
}

class _RelayConnection implements EgeonConnection {
  _RelayConnection(this._link, this._onEnd, this._onFrame, this._onDrop);

  final RelayLink _link;
  final void Function(RemoteTrouble trouble) _onEnd;
  final void Function(Uint8List frame) _onFrame;
  final void Function() _onDrop;

  /// Quem fechou fomos nós: não é queda.
  var _closed = false;

  static final _verdict = utf8.encode('{"verdict":');

  @override
  late final Stream<List<int>> input = _read();

  Stream<List<int>> _read() async* {
    RemoteTrouble? said;
    try {
      while (true) {
        final plain = await _link.next();
        if (plain == null) break;
        // Nenhuma linha de JSON tem o byte 0.
        if (plain.isNotEmpty && plain[0] == 0) {
          _onFrame(plain);
          continue;
        }
        if (_isVerdict(plain)) {
          said = _readVerdict(plain);
          break;
        }
        yield plain;
      }
      said ??= RelayLink.troubleOf(_link.closeCode);
    } on NoiseBroken {
      said = RemoteTrouble.impostor;
    } on Object {
      said = RemoteTrouble.offline;
    }
    _onDrop();
    if (!_closed) _onEnd(said);
    await _link.close();
  }

  /// A despedida vem numa mensagem só dela.
  static bool _isVerdict(Uint8List plain) {
    if (plain.length < _verdict.length) return false;
    for (var i = 0; i < _verdict.length; i++) {
      if (plain[i] != _verdict[i]) return false;
    }
    return true;
  }

  static RemoteTrouble _readVerdict(Uint8List plain) {
    final map = jsonDecode(utf8.decode(plain)) as Map<String, Object?>;
    return map['verdict'] == 'bye'
        ? RemoteTrouble.dismissed
        : RemoteTrouble.revoked;
  }

  @override
  void write(List<int> bytes) => _link.send(bytes);

  @override
  Future<void> close() {
    _closed = true;
    return _link.close();
  }
}
