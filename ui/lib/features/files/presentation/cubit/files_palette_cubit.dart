import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/web_surface.dart';

import '../../domain/entities/file_queries.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/query_files.dart';

part 'files_palette_state.dart';

/// Um comando do `>` do ⌘P.
enum PaletteCommand {
  save('Salvar'),
  split('Dividir o editor'),
  closeTab('Fechar a aba'),
  toggleSide('Arquivos ao lado'),
  search('Buscar nos arquivos'),
  history('Histórico do arquivo'),
  preview('Abrir prévia'),
  web('Abrir prévia web');

  const PaletteCommand(this.label);

  final String label;
}

/// A paleta ⌘P: arquivos pelo nome, `#` símbolos do arquivo ativo, `>`
/// comandos. Cada consulta nova vence as que ainda não voltaram.
class FilesPaletteCubit extends Cubit<FilesPaletteState> {
  FilesPaletteCubit({required this._query, this.activePath})
    : super(const PaletteFiles(query: '', items: [])) {
    unawaited(search(''));
  }

  final QueryFiles _query;

  /// O arquivo da aba ativa, para o `#`.
  final String? activePath;
  int _seq = 0;

  Future<void> search(String text) async {
    final seq = ++_seq;
    if (text.startsWith('>')) {
      final q = text.substring(1).trim().toLowerCase();
      emit(
        PaletteCommands(
          query: text,
          commands: [
            for (final c in PaletteCommand.values)
              if (c.label.toLowerCase().contains(q) &&
                  (c != PaletteCommand.web || hasWebSurface))
                c,
          ],
        ),
      );
      return;
    }
    if (text.startsWith('#')) {
      final path = activePath;
      final q = text.substring(1).trim().toLowerCase();
      if (path == null) {
        return emit(PaletteSymbols(query: text, symbols: const []));
      }
      try {
        final all = await _query.symbols(path);
        if (seq != _seq || isClosed) return;
        emit(
          PaletteSymbols(
            query: text,
            symbols: [
              for (final s in all)
                if (s.name.toLowerCase().contains(q)) s,
            ],
          ),
        );
      } on FilesError {
        if (seq == _seq && !isClosed) {
          emit(PaletteSymbols(query: text, symbols: const []));
        }
      }
      return;
    }
    try {
      final items = await _query.find(text);
      if (seq != _seq || isClosed) return;
      emit(PaletteFiles(query: text, items: items));
    } on FilesError {
      if (seq == _seq && !isClosed) {
        emit(PaletteFiles(query: text, items: const []));
      }
    }
  }
}
