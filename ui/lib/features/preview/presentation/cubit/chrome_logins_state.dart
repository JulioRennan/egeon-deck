part of 'chrome_logins_cubit.dart';

sealed class ChromeLoginsState {
  const ChromeLoginsState({this.failure});

  /// O que deu errado na última tentativa.
  final ChromeFailure? failure;
}

/// Nada veio do Chrome.
final class ChromeUnlinked extends ChromeLoginsState {
  const ChromeUnlinked({super.failure});
}

/// Trazendo os logins agora, ou esperando o usuário autorizar.
final class ChromeSyncing extends ChromeLoginsState {
  const ChromeSyncing(this.name);

  final String name;
}

/// Ligado a um perfil do Chrome e em dia com ele.
final class ChromeLinked extends ChromeLoginsState {
  const ChromeLinked(
    this.name, {
    required this.directory,
    this.syncedAt,
    super.failure,
  });

  final String name;
  final String directory;
  final DateTime? syncedAt;
}

/// Os logins vieram, mas não se atualizam mais.
final class ChromePaused extends ChromeLoginsState {
  const ChromePaused(this.name, {required this.directory, super.failure});

  final String name;
  final String directory;
}
