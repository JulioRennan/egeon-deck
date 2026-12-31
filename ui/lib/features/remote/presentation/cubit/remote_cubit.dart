import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/remote_access.dart';
import '../../domain/errors/remote_error.dart';
import '../../domain/repository/remote_repository.dart';

part 'remote_state.dart';

/// O acesso remoto na janela: a tela das Configurações, o ícone de celular
/// conectado e a pergunta de quem quer entrar leem daqui.
class RemoteCubit extends Cubit<RemoteState> {
  RemoteCubit(this._remote) : super(const RemoteWaiting()) {
    _subscription = _remote.watch().listen(
      (access) => emit(RemoteShown(access)),
    );
  }

  final RemoteRepository _remote;
  late final StreamSubscription<RemoteAccess> _subscription;

  Future<void> enable({required bool on}) =>
      _run(() => _remote.change(enabled: on));

  Future<void> keepAwake({required bool on}) =>
      _run(() => _remote.change(keepAwake: on));

  /// [accessKey] nula mantém a chave guardada.
  Future<void> useRelay(String relay, {String? accessKey}) =>
      _run(() => _remote.change(relay: relay, accessKey: accessKey));

  Future<void> pair({required bool on}) => _run(() => _remote.pair(on: on));

  Future<void> confirm({required bool accept}) =>
      _run(() => _remote.confirm(accept: accept));

  Future<void> rename(String device, String name) =>
      _run(() => _remote.rename(device, name));

  Future<void> revoke(String device) => _run(() => _remote.revoke(device));

  Future<void> disconnect(String device) =>
      _run(() => _remote.disconnect(device));

  /// O que o relay de [relay] respondeu, para quem está digitando o endereço.
  /// Nulo é que atendeu.
  Future<String?> test(String relay, {String? accessKey}) async {
    try {
      await _remote.test(relay, accessKey: accessKey);
      return null;
    } on RemoteError catch (error) {
      return _words(error);
    }
  }

  Future<void> _run(Future<void> Function() command) async {
    if (state case RemoteNotDone(:final access)) emit(RemoteShown(access));
    try {
      await command();
    } on RemoteError catch (error) {
      if (state case RemoteShown(:final access) when !isClosed) {
        emit(RemoteNotDone(access, _words(error)));
      }
    }
  }

  static String _words(RemoteError error) => switch (error) {
    RemoteRefused(:final message) => message,
    RemoteOffline() => 'Sem conexão com o core. Tente de novo.',
  };

  @override
  Future<void> close() async {
    await _subscription.cancel();
    return super.close();
  }
}
