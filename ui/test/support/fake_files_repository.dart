import 'dart:async';
import 'dart:math' as math;

import 'package:egeon_deck/commons/utils/text_edit.dart';

import 'package:egeon_deck/core/domain/entities/message_quote.dart';
import 'package:egeon_deck/features/preview/domain/entities/preview_bench.dart';
import 'package:egeon_deck/features/preview/domain/entities/preview_file.dart';
import 'package:egeon_deck/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_deck/features/preview/domain/repository/preview_repository.dart';
import 'package:egeon_deck/features/files/domain/entities/change_set.dart';
import 'package:egeon_deck/features/files/domain/entities/editor_layout.dart';
import 'package:egeon_deck/features/files/domain/entities/file_document.dart';
import 'package:egeon_deck/features/files/domain/entities/file_queries.dart';
import 'package:egeon_deck/features/files/domain/entities/files_board.dart';
import 'package:egeon_deck/features/files/domain/errors/files_error.dart';
import 'package:egeon_deck/features/files/domain/repository/files_repository.dart';

import 'text_edits.dart';

/// Os arquivos em memória: o [board] e os [files] dados chegam ao assinar;
/// [push]/[pushFile] fazem o core mandar de novo. O layout gravado volta pelo
/// tópico, como no core. [conflictNext] faz o próximo `write` esbarrar.
class FakeFilesRepository implements FilesRepository, PreviewRepository {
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

  /// Quantas assinaturas de `files/<bancada>` estão abertas.
  var boardWatchers = 0;

  @override
  Stream<FilesBoard> watchBoard(String workbenchId) {
    late final StreamController<FilesBoard> out;
    StreamSubscription<FilesBoard>? inner;
    out = StreamController<FilesBoard>(
      onListen: () {
        boardWatchers++;
        if (board case final current?) out.add(current);
        inner = _boards.stream.listen(out.add);
      },
      onCancel: () {
        boardWatchers--;
        return inner?.cancel();
      },
    );
    return out.stream;
  }

  /// O `workspaces` conta o layout do quadro, como o core faz ao guardá-lo.
  @override
  Stream<BenchEditor> watchEditor(String workbenchId) async* {
    BenchEditor of(FilesBoard b) => (layout: b.layout, root: b.root);
    if (board case final current?) yield of(current);
    yield* _boards.stream.map(of);
  }

  @override
  Stream<FileDocument> watchDocument(String workbenchId, String path) async* {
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

  /// Os pedidos de `file_syntax`; [syntaxOf] dá os trechos do texto inteiro
  /// (nulo: sem gramática) e [holdSyntax] segura a resposta até completar.
  /// Como o core, guarda a cópia de cada aba: com `base` responde só as
  /// linhas tocadas (`from`..`to`), e `base` que ele não tem pede `resync`.
  final syntaxAsked =
      <
        ({String path, int rev, String? text, int? base, List<TextEdit> edits})
      >[];
  final syntaxClosed = <String>[];
  List<int>? Function(String text) syntaxOf = (_) => null;
  Completer<void>? holdSyntax;
  final copies = <String, ({int rev, List<String> lines})>{};

  @override
  Future<FileSyntax> syntax(
    String workbenchId,
    String path, {
    required int rev,
    String? text,
    int? base,
    List<TextEdit> edits = const [],
  }) async {
    syntaxAsked.add((
      path: path,
      rev: rev,
      text: text,
      base: base,
      edits: edits,
    ));
    await holdSyntax?.future;
    if (text != null) {
      copies[path] = (rev: rev, lines: text.split('\n'));
      return (rev: rev, spans: syntaxOf(text), from: null, to: null);
    }
    final copy = copies[path];
    if (copy == null || copy.rev != base) throw const FilesResync();
    var lines = copy.lines;
    var from = lines.length;
    var to = 1;
    for (final e in edits) {
      lines = applyEdit(lines, e, '\n');
      from = math.min(from, e.fromLine);
      to = math.max(to, e.fromLine + '\n'.allMatches(e.text).length);
    }
    copies[path] = (rev: rev, lines: lines);
    final all = syntaxOf(lines.join('\n'));
    if (all == null) return (rev: rev, spans: null, from: null, to: null);
    return (
      rev: rev,
      spans: [
        for (var i = 0; i + 3 < all.length; i += 4)
          if (all[i] >= from && all[i] <= to) ...all.sublist(i, i + 4),
      ],
      from: from,
      to: to,
    );
  }

  @override
  Future<void> closeSyntax(String workbenchId, String path) async {
    syntaxClosed.add(path);
    copies.remove(path);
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

  @override
  Future<String> openPage(String workbenchId, String tab) =>
      throw UnimplementedError('só o celular');

  @override
  Future<void> closePage() => throw UnimplementedError('só o celular');

  @override
  Future<void> closeTab(String workbenchId, String tab) async {
    final now = board ?? const FilesBoard();
    push(now.withLayout(now.layout.closingPreview(tab)));
  }

  /// Segura a resposta do `files_layout` até completar.
  Completer<void>? holdLayout;

  /// O próximo `files_layout` recusado com este erro.
  FilesError? refuseLayout;

  /// Cada revisão mandada pelo `chat_send`.
  final reviews = <({String to, String text, List<MessageQuote> quotes})>[];

  /// A próxima revisão falha com este erro.
  FilesError? refuseReview;

  @override
  Future<void> sendReview(
    String workbenchId, {
    required String to,
    required List<MessageQuote> quotes,
    bool private = false,
  }) async {
    if (refuseReview case final error?) {
      refuseReview = null;
      throw _asPreview(error);
    }
    reviews.add((to: to, text: '', quotes: quotes));
    if (private) privateReviews++;
  }

  /// Quantas revisões foram pela conversa só com o agente.
  int privateReviews = 0;

  /// O que cada agente faz: `agentStates.add((node, 'working'))`.
  final agentStates = StreamController<(String, String)>.broadcast(sync: true);

  @override
  Stream<String> watchAgent(String workbenchId, String node) =>
      agentStates.stream.where((e) => e.$1 == node).map((e) => e.$2);

  /// A prévia lê os mesmos tópicos, com as entidades dela.
  @override
  Stream<PreviewBench> watchBench(String workbenchId) =>
      watchBoard(workbenchId).map((b) => PreviewBench.fromMap(b.toMap()));

  @override
  Stream<PreviewFile> watchFile(String workbenchId, String path) =>
      watchDocument(
        workbenchId,
        path,
      ).map((f) => PreviewFile.fromMap(f.toMap()));

  /// A recusa do core como a prévia a vê.
  static PreviewError _asPreview(FilesError error) => switch (error) {
    FilesRefused(:final message) ||
    FilesConflict(:final message) => PreviewRefused(message),
    FilesOffline() || FilesResync() => const PreviewOffline(),
  };

  /// O que foi aberto no navegador.
  final browsed = <String>[];

  @override
  Future<void> openInBrowser(String url) async => browsed.add(url);

  /// Os `file_serve` pedidos; [serveError] faz o core recusar.
  final served = <String>[];
  FilesError? serveError;

  @override
  Future<String> serveFile(String workbenchId, String path) async {
    served.add(path);
    if (serveError case final error?) throw _asPreview(error);
    return 'http://127.0.0.1:43127/'
        '${path.split('/').map(Uri.encodeComponent).join('/')}';
  }

  /// O diff, os commits e os turnos que o core responde, e o que foi pedido.
  List<ChangedPath> changed = const [];
  CommitLog commitLog = const CommitLog();
  TurnLog turnLog = const TurnLog();
  FilesError? refuseChanges;
  final ranges = <Map<String, Object?>>[];

  @override
  Future<List<ChangedPath>> changes(
    String workbenchId,
    ChangesRange range,
  ) async {
    ranges.add(range.toMap());
    if (refuseChanges case final error?) throw error;
    return changed;
  }

  @override
  Future<CommitLog> commits(String workbenchId) async => commitLog;

  @override
  Future<TurnLog> turns(String workbenchId) async => turnLog;
}
