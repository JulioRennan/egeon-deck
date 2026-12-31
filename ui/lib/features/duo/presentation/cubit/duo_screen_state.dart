part of 'duo_screen_cubit.dart';

sealed class DuoScreenState {
  const DuoScreenState();

  /// O Duo na tela; nulo, quem está nela é a bancada, ou todos eles.
  String? get duo => switch (this) {
    DuoScreenClosed() || DuoScreenAll() => null,
    DuoScreenOpen(:final duo) || DuoScreenSettings(:final duo) => duo,
  };

  /// A bancada está coberta.
  bool get isOpen => this is! DuoScreenClosed;
}

final class DuoScreenClosed extends DuoScreenState {
  const DuoScreenClosed();
}

final class DuoScreenOpen extends DuoScreenState {
  const DuoScreenOpen(this.duo, {this.tab = DuoTab.talk, this.job});

  @override
  final String duo;
  final DuoTab tab;

  /// A tarefa que se veio ver: nasce com a lista aberta.
  final String? job;
}

/// A configuração dele, no lugar da conversa.
final class DuoScreenSettings extends DuoScreenState {
  const DuoScreenSettings(this.duo);

  @override
  final String duo;
}

/// Todos os Duos, lado a lado.
final class DuoScreenAll extends DuoScreenState {
  const DuoScreenAll();
}
