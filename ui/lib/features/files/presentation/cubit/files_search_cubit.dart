import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/file_queries.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/query_files.dart';

part 'files_search_state.dart';

/// A busca no conteúdo (⌘⇧F). Cada consulta nova vence as anteriores.
class FilesSearchCubit extends Cubit<FilesSearchState> {
  FilesSearchCubit({required this._query}) : super(const SearchIdle());

  final QueryFiles _query;
  int _seq = 0;
  bool regex = false;
  bool caseSensitive = false;

  Future<void> search(String text) async {
    final seq = ++_seq;
    if (text.trim().isEmpty) return emit(const SearchIdle());
    emit(SearchRunning(text));
    try {
      final results = await _query.search(
        text,
        regex: regex,
        caseSensitive: caseSensitive,
      );
      if (seq != _seq || isClosed) return;
      emit(SearchFound(text, results));
    } on FilesRefused catch (error) {
      if (seq == _seq && !isClosed) emit(SearchFailed(text, error.message));
    } on FilesError {
      if (seq == _seq && !isClosed) emit(SearchIdle());
    }
  }
}
