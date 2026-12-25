import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/chrome_logins.dart';

part 'chrome_logins_state.dart';

/// Os logins do Chrome no perfil em que a prévia web abriu (decisão 121).
class ChromeLoginsCubit extends Cubit<ChromeLoginsState> {
  ChromeLoginsCubit({required this.profileId, required this._logins})
    : super(const ChromeUnlinked()) {
    _status = _logins.watch(profileId).listen(_onStatus);
  }

  final String profileId;
  final ChromeLogins _logins;
  StreamSubscription<ChromeLinkStatus>? _status;

  Future<List<ChromeProfile>> profiles() => _logins.profiles();

  Future<void> link(ChromeProfile profile) async {
    // Já ocupado enquanto o macOS pergunta pelo chaveiro.
    emit(ChromeSyncing(profile.name));
    _onStatus(await _logins.link(profileId, profile.directory));
  }

  Future<void> sync() async => _onStatus(await _logins.sync(profileId));

  Future<void> unlink() async => _onStatus(await _logins.unlink(profileId));

  Future<void> clear() async => _onStatus(await _logins.clear(profileId));

  void _onStatus(ChromeLinkStatus s) {
    if (isClosed) return;
    final directory = s.directory;
    emit(switch (s) {
      ChromeLinkStatus(running: true) => ChromeSyncing(s.name),
      _ when directory == null => ChromeUnlinked(failure: s.failure),
      ChromeLinkStatus(active: true) => ChromeLinked(
        s.name,
        directory: directory,
        syncedAt: s.syncedAt,
        failure: s.failure,
      ),
      _ => ChromePaused(s.name, directory: directory, failure: s.failure),
    });
  }

  @override
  Future<void> close() async {
    await _status?.cancel();
    return super.close();
  }
}
