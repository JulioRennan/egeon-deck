import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../domain/entities/file_queries.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/query_files.dart';
import 'files_session.dart';

part 'files_tree_state.dart';

/// A árvore "Projeto" de uma bancada: as pastas abertas (guardadas na
/// [FilesSession], para a troca de modo não fechar tudo) e o que tem em cada
/// uma, pedido ao core quando a pasta abre.
class FilesTreeCubit extends Cubit<FilesTreeState> {
  FilesTreeCubit({
    required this.workbenchId,
    required this._query,
    required FilesSession session,
  }) : _expanded = session.expanded(workbenchId),
       super(const FilesTreeLoading()) {
    unawaited(refresh());
  }

  final String workbenchId;
  final QueryFiles _query;
  final Set<String> _expanded;
  final _entries = <String, List<FileEntry>>{};

  /// Relê a raiz e cada pasta aberta (o `git status` mudou: pode ter
  /// arquivo novo ou apagado).
  Future<void> refresh() async {
    await Future.wait([
      for (final dir in {'', ..._expanded}) _load(dir),
    ]);
    _show();
  }

  Future<void> toggle(String dir) async {
    if (_expanded.remove(dir)) return _show();
    _expanded.add(dir);
    _show();
    if (!_entries.containsKey(dir)) {
      await _load(dir);
      _show();
    }
  }

  /// Abre as pastas até [path], para o arquivo aparecer na árvore.
  Future<void> reveal(String path) async {
    final parts = path.split('/')..removeLast();
    final dirs = [
      for (var i = 1; i <= parts.length; i++) parts.take(i).join('/'),
    ];
    final missing = [
      for (final d in dirs)
        if (_expanded.add(d) || !_entries.containsKey(d)) d,
    ];
    if (missing.isEmpty) return;
    await Future.wait([for (final d in missing) _load(d)]);
    _show();
  }

  Future<void> _load(String dir) async {
    try {
      _entries[dir] = await _query.list(dir);
    } on FilesError {
      // A pasta sumiu ou o core caiu: fica o que havia; o próximo quadro
      // relê.
      if (dir != '') _expanded.remove(dir);
    }
  }

  void _show() {
    if (isClosed) return;
    emit(
      FilesTreeShown(
        entries: Map.unmodifiable(_entries),
        expanded: Set.unmodifiable(_expanded),
      ),
    );
  }
}
