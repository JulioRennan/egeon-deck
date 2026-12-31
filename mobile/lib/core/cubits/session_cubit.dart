import 'dart:async';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../adapters/relay_transport.dart';
import '../domain/entities/paired_computer.dart';
import '../domain/errors/remote_trouble.dart';
import '../domain/repository/device_vault.dart';

sealed class SessionState {
  const SessionState();
}

/// O cofre ainda não respondeu.
final class SessionOpening extends SessionState {
  const SessionOpening();
}

final class SessionUnpaired extends SessionState {
  const SessionUnpaired();
}

final class SessionPaired extends SessionState {
  const SessionPaired(this.computer, {this.online = false, this.trouble});

  final PairedComputer computer;
  final bool online;

  /// Por que não está no ar; nulo enquanto conecta pela primeira vez.
  final RemoteTrouble? trouble;
}

/// A ligação com o computador: qual é, se está no ar e por que caiu.
class SessionCubit extends Cubit<SessionState> {
  SessionCubit(this._vault, this._transport, this._client)
    : super(const SessionOpening()) {
    _subscriptions = [
      _client.links.listen(_onLink),
      _transport.troubles.listen(_onTrouble),
      _transport.names.listen(_onName),
    ];
  }

  final DeviceVault _vault;
  final RelayTransport _transport;
  final EgeonSocketClient _client;
  late final List<StreamSubscription<Object?>> _subscriptions;

  /// Depois do desbloqueio: antes dele o app não fala com o computador.
  Future<void> open() async {
    _client.start();
    if (state is SessionPaired) {
      _transport.resume();
      return;
    }
    final computer = await _vault.computer();
    if (isClosed) return;
    if (computer == null) {
      emit(const SessionUnpaired());
    } else {
      adopt(computer);
    }
  }

  void adopt(PairedComputer computer) {
    emit(SessionPaired(computer));
    _transport.use(computer);
  }

  void lock() => _transport.pause();

  /// O app voltou à frente: a conexão de antes pode ter morrido em silêncio.
  void wake() {
    if (state is SessionPaired) _client.reconnect();
  }

  /// "Tentar agora", inclusive depois de o computador nos mandar sair.
  void retry() {
    if (state case SessionPaired(:final computer)) {
      emit(SessionPaired(computer));
    }
    _transport.resume();
    _client.retryNow();
  }

  Future<void> forget() async {
    _transport.forget();
    await _vault.forget();
    if (!isClosed) emit(const SessionUnpaired());
  }

  void _onLink(EgeonLink link) {
    if (state case SessionPaired(:final computer, :final trouble)) {
      final online = link == EgeonLink.connected;
      emit(
        SessionPaired(
          computer,
          online: online,
          trouble: online ? null : trouble,
        ),
      );
    }
  }

  void _onTrouble(RemoteTrouble trouble) {
    if (state case SessionPaired(:final computer)) {
      emit(SessionPaired(computer, trouble: trouble));
    }
  }

  void _onName(String name) {
    if (state case SessionPaired(:final computer, :final online)
        when name != computer.name) {
      final renamed = computer.named(name);
      unawaited(_vault.remember(renamed));
      emit(SessionPaired(renamed, online: online));
    }
  }

  @override
  Future<void> close() async {
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    return super.close();
  }
}
