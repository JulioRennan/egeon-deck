import '../../../../commons/utils/wire.dart';

/// Como está a conexão com o relay.
enum RemoteLink {
  off,
  connecting,
  online,
  reconnecting,
  failed;

  static RemoteLink parse(Object? raw) =>
      values.firstWhere((link) => link.name == raw, orElse: () => off);
}

/// Um celular pareado.
class RemoteDevice {
  const RemoteDevice({
    required this.id,
    required this.name,
    required this.online,
    this.lastSeen,
  });

  final String id;
  final String name;

  /// Conectado agora.
  final bool online;
  final DateTime? lastSeen;

  factory RemoteDevice.fromMap(Map<String, Object?> map) => RemoteDevice(
    id: map['id']! as String,
    name: map['name'] as String? ?? '',
    online: map['online'] as bool? ?? false,
    lastSeen: switch (map['last_seen']) {
      final int seconds => _moment(seconds),
      _ => null,
    },
  );
}

/// O código na tela ou, com [asking], o celular que o leu e espera um sim.
class RemotePairing {
  const RemotePairing({
    this.qr = const [],
    this.link = '',
    this.expiresAt,
    this.asking,
    this.replaces,
  });

  /// Uma linha de `0` e `1` por fileira do desenho.
  final List<String> qr;
  final String link;
  final DateTime? expiresAt;
  final String? asking;

  /// O nome da conexão antiga do mesmo celular, que sai se este entrar.
  final String? replaces;

  factory RemotePairing.fromMap(Map<String, Object?> map) => RemotePairing(
    qr: [for (final row in map['qr'] as List<Object?>? ?? []) row! as String],
    link: map['link'] as String? ?? '',
    expiresAt: switch (map['expires_at']) {
      final int seconds when seconds > 0 => _moment(seconds),
      _ => null,
    },
    asking: map['asking'] as String?,
    replaces: map['replaces'] as String?,
  );
}

/// O acesso remoto deste computador (decisão 138), inteiro a cada mudança.
class RemoteAccess {
  const RemoteAccess({
    this.enabled = false,
    this.link = RemoteLink.off,
    this.problem,
    this.relay = '',
    this.defaultRelay = '',
    this.keepAwake = false,
    this.devices = const [],
    this.pairing,
  });

  final bool enabled;
  final RemoteLink link;
  final String? problem;
  final String relay;
  final String defaultRelay;
  final bool keepAwake;
  final List<RemoteDevice> devices;
  final RemotePairing? pairing;

  /// O relay é o de desenvolvimento, dentro deste computador: um celular de
  /// verdade procuraria por ele em si mesmo.
  bool get relayIsHere => switch (Uri.tryParse(relay)?.host) {
    '127.0.0.1' || 'localhost' => true,
    _ => false,
  };

  List<RemoteDevice> get connected => [
    for (final device in devices)
      if (device.online) device,
  ];

  factory RemoteAccess.fromMap(Map<String, Object?> map) => RemoteAccess(
    enabled: map['enabled'] as bool? ?? false,
    link: RemoteLink.parse(map['link']),
    problem: map['problem'] as String?,
    relay: map['relay'] as String? ?? '',
    defaultRelay: map['default_relay'] as String? ?? '',
    keepAwake: map['keep_awake'] as bool? ?? false,
    devices: mapList(map['devices'], RemoteDevice.fromMap),
    pairing: map['pairing'] == null
        ? null
        : RemotePairing.fromMap(map['pairing']! as Map<String, Object?>),
  );
}

DateTime _moment(int seconds) =>
    DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
