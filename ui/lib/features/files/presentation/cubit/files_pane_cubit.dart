import 'package:flutter_bloc/flutter_bloc.dart';

import '../widgets/files_rail.dart';

/// O que a lateral dos arquivos mostra; nulo, recolhida. Estado passageiro de
/// tela, num cubit para os atalhos (⌘⇧F) alcançarem a lateral.
class FilesPaneCubit extends Cubit<FilesPane?> {
  FilesPaneCubit() : super(FilesPane.explorer);

  /// O botão do trilho: o mesmo de novo recolhe.
  void toggle(FilesPane pane) => emit(state == pane ? null : pane);

  void show(FilesPane pane) => emit(pane);
}
