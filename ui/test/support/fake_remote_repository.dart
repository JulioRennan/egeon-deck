import 'dart:async';

import 'package:egeon_deck/features/remote/domain/entities/remote_access.dart';
import 'package:egeon_deck/features/remote/domain/errors/remote_error.dart';
import 'package:egeon_deck/features/remote/domain/repository/remote_repository.dart';

/// O acesso remoto de mentira: anota os pedidos em [log] e mostra o que o teste
/// mandar por [access].
class FakeRemoteRepository implements RemoteRepository {
  final access = StreamController<RemoteAccess>.broadcast();
  final log = <String>[];

  /// O próximo pedido é recusado com isto.
  String? refusal;

  Future<void> _did(String what) async {
    log.add(what);
    final no = refusal;
    refusal = null;
    if (no != null) throw RemoteRefused(no);
  }

  @override
  Stream<RemoteAccess> watch() => access.stream;

  @override
  Future<void> change({
    bool? enabled,
    String? relay,
    String? accessKey,
    bool? keepAwake,
  }) => _did(
    [
      if (enabled != null) 'ligado=$enabled',
      if (relay != null) 'relay=$relay',
      if (accessKey != null) 'chave=$accessKey',
      if (keepAwake != null) 'acordado=$keepAwake',
    ].join(' '),
  );

  @override
  Future<void> test(String relay, {String? accessKey}) => _did('teste=$relay');

  @override
  Future<void> pair({required bool on}) => _did('parear=$on');

  @override
  Future<void> confirm({required bool accept}) => _did('aceito=$accept');

  @override
  Future<void> rename(String device, String name) =>
      _did('renomeia=$device:$name');

  @override
  Future<void> revoke(String device) => _did('revoga=$device');

  @override
  Future<void> disconnect(String device) => _did('desconecta=$device');
}
