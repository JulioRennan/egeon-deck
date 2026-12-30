import 'dart:async';

import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_thread.dart';
import 'package:egeon_client/features/chat/domain/repository/chat_repository.dart';
import 'package:egeon_client/features/chat/domain/usecase/watch_chat.dart';
import 'package:egeon_client/features/usage/domain/repository/usage_repository.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// O que uma bancada de pé está fazendo agora.
class BenchNow {
  const BenchNow({this.thread, this.spent});

  /// Nula até a primeira chegar.
  final ChatThread? thread;

  /// O gasto, pronto do core ("US$ 1,46"); nulo sem gasto.
  final String? spent;
}

class TeamState {
  const TeamState({this.org, this.now = const {}, this.at});

  /// Nula até a primeira chegar. Com a rede caída, fica a última.
  final Organization? org;

  /// Só as de pé, pelo id.
  final Map<String, BenchNow> now;

  /// Quando chegou a última notícia do computador.
  final DateTime? at;

  BenchNow of(String bench) => now[bench] ?? const BenchNow();
}

/// O time inteiro do computador: a árvore e, de cada bancada de pé, a conversa e
/// o gasto. Um só para o Início, a lista, a busca e o selo da aba.
class TeamCubit extends Cubit<TeamState> {
  TeamCubit(Stream<Organization> tree, this._chat, this._usage)
    : super(const TeamState()) {
    _subscription = tree.listen(_onTree);
  }

  final ChatRepository _chat;
  final UsageRepository _usage;
  late final StreamSubscription<Organization> _subscription;
  final _watched = <String, List<StreamSubscription<Object?>>>{};
  final _now = <String, BenchNow>{};

  void _onTree(Organization org) {
    final live = {
      for (final bench in org.workbenches)
        if (bench.live) bench.id,
    };
    for (final gone in {..._watched.keys}.difference(live)) {
      _stop(gone);
      _now.remove(gone);
    }
    for (final id in live) {
      _watched.putIfAbsent(id, () => _watch(id));
    }
    _tell(org);
  }

  List<StreamSubscription<Object?>> _watch(String bench) => [
    WatchChat(_chat)(bench).listen((thread) {
      _now[bench] = BenchNow(thread: thread, spent: _now[bench]?.spent);
      _tell();
    }),
    _usage.watch(bench).listen((view) {
      _now[bench] = BenchNow(
        thread: _now[bench]?.thread,
        spent: view.pill.empty ? null : view.pill.text,
      );
      _tell();
    }),
  ];

  void _tell([Organization? org]) {
    if (isClosed) return;
    emit(TeamState(org: org ?? state.org, now: {..._now}, at: DateTime.now()));
  }

  void _stop(String bench) {
    for (final subscription in _watched.remove(bench) ?? const []) {
      unawaited(subscription.cancel());
    }
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    [..._watched.keys].forEach(_stop);
    return super.close();
  }
}
