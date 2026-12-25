import 'dart:async';

import 'package:flutter/services.dart';

/// Um perfil do Chrome desta conta do sistema.
class ChromeProfile {
  const ChromeProfile({
    required this.directory,
    required this.name,
    this.email = '',
  });

  /// A pasta do perfil, que o identifica.
  final String directory;
  final String name;
  final String email;
}

/// Por que os logins do Chrome não vieram.
enum ChromeFailure {
  /// O macOS não deixou ler a senha do Chrome no chaveiro.
  keychain,

  /// O Chrome, ou o perfil dele, não está mais lá.
  missing,

  /// Os cookies não abriram.
  unreadable,
}

/// A ligação de um perfil da prévia com um do Chrome. Sem [directory], nunca
/// houve.
class ChromeLinkStatus {
  const ChromeLinkStatus({
    this.directory,
    this.name = '',
    this.active = false,
    this.running = false,
    this.syncedAt,
    this.failure,
  });

  factory ChromeLinkStatus.fromMap(Map<Object?, Object?> map) =>
      ChromeLinkStatus(
        directory: map['directory'] as String?,
        name: map['name'] as String? ?? '',
        active: map['active'] as bool? ?? false,
        running: map['running'] as bool? ?? false,
        syncedAt: switch (map['syncedAt']) {
          final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
          _ => null,
        },
        failure: switch (map['error']) {
          null => null,
          final error => ChromeFailure.values.firstWhere(
            (f) => f.name == error,
            orElse: () => ChromeFailure.unreadable,
          ),
        },
      );

  final String? directory;
  final String name;
  final bool active;
  final bool running;
  final DateTime? syncedAt;
  final ChromeFailure? failure;
}

/// Os logins do Chrome na prévia web (decisão 121). Quem lê, copia e
/// sincroniza é o runner; aqui só se pede e se acompanha. Cookie nenhum passa
/// por este canal.
abstract interface class ChromeLogins {
  Future<List<ChromeProfile>> profiles();

  /// O estado de [profileId] (o perfil da prévia) agora e a cada mudança.
  Stream<ChromeLinkStatus> watch(String profileId);

  /// Traz tudo de [directory] e passa a sincronizar.
  Future<ChromeLinkStatus> link(String profileId, String directory);

  Future<ChromeLinkStatus> sync(String profileId);

  /// Para de sincronizar; o que veio fica.
  Future<ChromeLinkStatus> unlink(String profileId);

  /// Tira o que veio do Chrome.
  Future<ChromeLinkStatus> clear(String profileId);
}

class ChannelChromeLogins implements ChromeLogins {
  ChannelChromeLogins() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'changed') {
        _changes.add((call.arguments as Map).cast<Object?, Object?>());
      }
    });
  }

  static const _channel = MethodChannel('egeon/chrome');
  final _changes = StreamController<Map<Object?, Object?>>.broadcast();

  Future<ChromeLinkStatus> _ask(
    String method,
    String profileId, [
    Map<String, Object?> args = const {},
  ]) async {
    final map = await _channel.invokeMapMethod<Object?, Object?>(method, {
      'profileId': profileId,
      ...args,
    });
    return ChromeLinkStatus.fromMap(map ?? const {});
  }

  @override
  Future<List<ChromeProfile>> profiles() async => [
    for (final p
        in await _channel.invokeListMethod<Map<Object?, Object?>>('profiles') ??
            const <Map<Object?, Object?>>[])
      ChromeProfile(
        directory: p['directory']! as String,
        name: p['name']! as String,
        email: p['email'] as String? ?? '',
      ),
  ];

  @override
  Stream<ChromeLinkStatus> watch(String profileId) {
    late final StreamController<ChromeLinkStatus> out;
    StreamSubscription<Map<Object?, Object?>>? changes;
    out = StreamController(
      onListen: () {
        // Ouve antes de perguntar: mudança no meio não se perde.
        changes = _changes.stream
            .where((map) => map['profileId'] == profileId)
            .listen((map) => out.add(ChromeLinkStatus.fromMap(map)));
        unawaited(
          _ask('status', profileId).then((status) {
            if (!out.isClosed) out.add(status);
          }),
        );
      },
      onCancel: () async {
        await changes?.cancel();
        await out.close();
      },
    );
    return out.stream;
  }

  @override
  Future<ChromeLinkStatus> link(String profileId, String directory) =>
      _ask('link', profileId, {'directory': directory});

  @override
  Future<ChromeLinkStatus> sync(String profileId) => _ask('sync', profileId);

  @override
  Future<ChromeLinkStatus> unlink(String profileId) =>
      _ask('unlink', profileId);

  @override
  Future<ChromeLinkStatus> clear(String profileId) => _ask('clear', profileId);
}
