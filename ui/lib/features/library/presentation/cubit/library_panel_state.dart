part of 'library_panel_cubit.dart';

sealed class LibraryPanelState {
  const LibraryPanelState();

  /// A parte aberta; nula, o painel está fechado.
  LibrarySection? get section => switch (this) {
    LibraryPanelClosed() => null,
    LibraryPanelOpen(:final section) => section,
  };
}

final class LibraryPanelClosed extends LibraryPanelState {
  const LibraryPanelClosed();
}

final class LibraryPanelOpen extends LibraryPanelState {
  const LibraryPanelOpen(this.section, {this.highlight});

  @override
  final LibrarySection section;

  /// O item que acabou de ser salvo fora da barra.
  final String? highlight;
}
