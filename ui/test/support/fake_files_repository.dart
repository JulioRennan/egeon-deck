import 'dart:async';

import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/file_queries.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/domain/errors/files_error.dart';
import 'package:egeon_deck/features/files/domain/repository/files_repository.dart';

/// Os arquivos em memória: o [board] e os [files] dados chegam ao assinar;
/// [push]/[pushFile] fazem o core mandar de novo. O layout gravado volta pelo
/// tópico, como no core. [conflictNext] faz o próximo `write` esbarrar.
class FakeFilesRepository implements FilesRepository {
  FakeFilesRepository({
    this.board,
    Map<String, FileDocument>? files,
    Map<String, List<FileEntry>>? dirs,
    this.found = const [],
    this.symbolList = const [],
    this.results = const SearchResults(),
  }) : files = files ?? {},
       dirs = dirs ?? {};

  FilesBoard? board;
  final Map<String, FileDocument> files;
  final Map<String, List<FileEntry>> dirs;
  List<FoundFile> found;
  List<FileSymbol> symbolList;
  SearchResults results;
  bool conflictNext = false;

  /// O próximo `write` recusado com este erro.
  FilesError? refuseNext;

  /// Como o core: o evento do tópico com o texto gravado sai antes da
  /// resposta do `file_write`. [beforeReply] roda antes do evento (digitar
  /// durante a gravação).
  bool echoWrites = false;
  Future<void> Function()? beforeReply;
  final writes = <({String path, String text, String version, bool force})>[];
  final layouts = <EditorLayout>[];
  final listed = <String>[];
  final queries = <String>[];
  final _boards = StreamController<FilesBoard>.broadcast();
  final _files = StreamController<FileDocument>.broadcast();
  int _version = 100;

  void push(FilesBoard next) {
    board = next;
    _boards.add(next);
  }

  void pushFile(FileDocument next) {
    files[next.path] = next;
    _files.add(next);
  }

  @override
  Stream<FilesBoard> watchBoard(String workbenchId) async* {
    if (board case final current?) yield current;
    yield* _boards.stream;
  }

  @override
  Stream<FileDocument> watchFile(String workbenchId, String path) async* {
    if (files[path] case final current?) yield current;
    yield* _files.stream.where((f) => f.path == path);
  }

  @override
  Future<List<FileEntry>> list(String workbenchId, String dir) async {
    listed.add(dir);
    return dirs[dir] ?? const [];
  }

  @override
  Future<List<FoundFile>> find(
    String workbenchId,
    String query, {
    int? limit,
  }) async {
    queries.add(query);
    return found;
  }

  @override
  Future<SearchResults> search(
    String workbenchId,
    String query, {
    bool regex = false,
    bool caseSensitive = false,
    int? limit,
  }) async {
    queries.add(query);
    return results;
  }

  @override
  Future<String> write(
    String workbenchId,
    String path, {
    required String text,
    required String version,
    bool force = false,
  }) async {
    writes.add((path: path, text: text, version: version, force: force));
    await beforeReply?.call();
    if (refuseNext case final error?) {
      refuseNext = null;
      throw error;
    }
    if (conflictNext && !force) {
      conflictNext = false;
      throw const FilesConflict(
        'o arquivo mudou no disco desde que você abriu',
      );
    }
    final next = '${_version++}';
    final current = files[path];
    if (echoWrites && current != null) {
      pushFile(current.saved(text, next));
      await Future<void>.delayed(Duration.zero);
    }
    return next;
  }

  @override
  Future<List<FileSymbol>> symbols(String workbenchId, String path) async =>
      symbolList;

  /// Os pedidos de `file_syntax`; [syntaxOf] dá os trechos (nulo: sem
  /// gramática) e [holdSyntax] segura a resposta até completar.
  final syntaxAsked = <({String path, String text, int rev})>[];
  List<int>? Function(String text) syntaxOf = (_) => null;
  Completer<void>? holdSyntax;

  @override
  Future<FileSyntax> syntax(
    String workbenchId,
    String path, {
    required String text,
    required int rev,
  }) async {
    syntaxAsked.add((path: path, text: text, rev: rev));
    await holdSyntax?.future;
    return (rev: rev, spans: syntaxOf(text));
  }

  @override
  Future<void> setLayout(String workbenchId, EditorLayout layout) async {
    layouts.add(layout);
    await holdLayout?.future;
    if (refuseLayout case final error?) {
      refuseLayout = null;
      throw error;
    }
    push((board ?? const FilesBoard()).withLayout(layout));
  }

  /// Segura a resposta do `files_layout` até completar.
  Completer<void>? holdLayout;

  /// O próximo `files_layout` recusado com este erro.
  FilesError? refuseLayout;
}
