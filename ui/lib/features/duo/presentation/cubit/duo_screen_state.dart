part of 'duo_screen_cubit.dart';

sealed class DuoScreenState {
  const DuoScreenState();

  /// O Duo na tela; nulo, quem está nela é a bancada.
  String? get duo => switch (this) {
    DuoScreenClosed() => null,
    DuoScreenOpen(:final duo) => duo,
  };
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
