import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/features/library/domain/entities/library.dart';

part 'library_panel_state.dart';

/// O painel da biblioteca ao lado do trilho: fechado, ou numa das partes. Um
/// só para a casca: os botões do trilho e o painel leem o mesmo.
class LibraryPanelCubit extends Cubit<LibraryPanelState> {
  LibraryPanelCubit() : super(const LibraryPanelClosed());

  /// O botão do trilho: abre a parte dele, ou fecha se já é ela.
  void toggle(LibrarySection section) => emit(
    state.section == section
        ? const LibraryPanelClosed()
        : LibraryPanelOpen(section),
  );

  /// Abre em [section], com [highlight] em destaque.
  void show(LibrarySection section, {String? highlight}) =>
      emit(LibraryPanelOpen(section, highlight: highlight));

  void hide() => emit(const LibraryPanelClosed());
}
