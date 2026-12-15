import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/web_surface.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../domain/entities/file_document.dart';
import '../../domain/entities/files_board.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/watch_files.dart';

part 'web_preview_state.dart';

/// O perfil da prévia web: um data store só dela, longe dos perfis do nó web
/// (os cookies do servidor de dev não se misturam com os pessoais).
const webPreviewProfile = 'prévia';
const webPreviewProfileId = '4e7c9a52-1d3b-4f86-a0e2-9b5c7d1e3f48';

/// A prévia web de uma aba (decisão 98): dona da página nativa, do console e
/// do "escolher elemento", e recarrega a página quando um agente da bancada
/// grava um arquivo (as mudanças de `files/<bancada>`), depois de [pause].
/// Com [file], a página é o `.html` da bancada (`preview:<caminho>`), lido do
/// disco, e recarrega também quando ele ou o git da bancada muda.
class WebPreviewCubit extends Cubit<WebPreviewState> {
  WebPreviewCubit({
    required this.workbenchId,
    required this.url,
    required String script,
    required WebSurfaceFactory create,
    required WatchFilesBoard watch,
    WatchFile? watchFile,
    this.file,
    this.opener,
    this.pause = const Duration(milliseconds: 300),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       controller = create(webPreviewProfile, webPreviewProfileId),
       super(WebBrowsing(url: url, agent: opener)) {
    _pages = controller.states.listen(_onPage);
    _messages = controller.messages.listen(_onMessage);
    _boards = watch(workbenchId).listen(
      _onBoard,
      onError: (Object error) {
        if (error is! FilesError) throw error;
      },
    );
    if (file case final path? when watchFile != null) {
      _document = watchFile(workbenchId, path).listen(
        _onDocument,
        onError: (Object error) {
          if (error is! FilesError) throw error;
        },
      );
    }
    unawaited(_start(script));
  }

  /// O `.html` da bancada que a aba mostra, relativo à raiz; nulo numa aba
  /// de endereço.
  final String? file;

  final String workbenchId;

  /// O endereço da aba.
  final String url;

  /// O agente que abriu a aba (o ⌥-clique num link dele), se foi um.
  final String? opener;
  final Duration pause;
  final DateTime Function() _now;

  /// A página nativa, que o widget mostra.
  final WebSurfaceController controller;

  StreamSubscription<WebPageState>? _pages;
  StreamSubscription<Map<String, Object?>>? _messages;
  StreamSubscription<FilesBoard>? _boards;
  StreamSubscription<FileDocument>? _document;
  Timer? _reload;
  bool _inspected = false;
  bool _fileLoaded = false;
  Map<String, GitMark>? _status;
  String? _version;

  /// O que cada agente mudou em cada arquivo no último quadro: o que muda de
  /// um quadro ao outro é gravação nova.
  Map<(String, String), (DateTime?, int, int)>? _seen;
  String _root = '';
  String? _wrote;

  Future<void> _start(String script) async {
    await controller.inspect(script);
    _inspected = true;
    if (file == null) {
      await controller.load(url);
    } else {
      await _loadFile();
    }
  }

  /// O `file://` precisa da raiz da bancada, que chega com o primeiro quadro.
  Future<void> _loadFile() async {
    final path = file;
    if (path == null || _fileLoaded || !_inspected || _root.isEmpty) return;
    _fileLoaded = true;
    await controller.loadFile(fileIn(_root, path), readAccess: _root);
  }

  void _onDocument(FileDocument document) {
    if (isClosed) return;
    final before = _version;
    _version = document.version;
    if (before != null && before != document.version) _schedule(file);
  }

  void _onPage(WebPageState page) {
    if (isClosed) return;
    final console = page.url != state.page?.url ? const <ConsoleEntry>[] : null;
    _emit(page: page, console: console);
  }

  void _onMessage(Map<String, Object?> message) {
    if (isClosed) return;
    switch (message['type']) {
      case 'console':
        final level = message['level'] == 'error'
            ? ConsoleLevel.error
            : ConsoleLevel.warn;
        final entry = ConsoleEntry(
          level: level,
          text: message['text'] as String? ?? '',
          at: _now(),
        );
        // A lista é para ler, não um log: fica com o fim.
        final kept = [...state.console, entry];
        _emit(
          console: kept.length > 200 ? kept.sublist(kept.length - 200) : kept,
        );
      case 'pick':
        _emitPicked(PickedElement.fromMessage(message, root: _root));
      case 'pickCancel':
        _emit(situation: _Situation.browsing);
    }
  }

  void _onBoard(FilesBoard board) {
    if (isClosed) return;
    _root = board.root;
    final now = {
      for (final c in board.changes)
        for (final f in c.files) (c.node, f.path): (f.at, f.added, f.removed),
    };
    final seen = _seen;
    _seen = now;
    final status = _status;
    _status = board.status;
    if (seen == null) {
      // O quadro de antes de a aba abrir: quem salvou por último é quem a
      // barra promete seguir, mas não é motivo de recarregar.
      final last = _latest(now.entries);
      if (last != null && opener == null) _emit(agent: last.$1);
      unawaited(_loadFile());
      return;
    }
    final fresh = _latest(now.entries.where((e) => seen[e.key] != e.value));
    // A página do disco segue também o que ninguém atribuiu (você salvando
    // noutro editor): o git da bancada mudou.
    final disk = file != null && !mapEquals(status, board.status);
    if (fresh == null && !disk) return;
    if (fresh != null) _emit(agent: opener ?? fresh.$1);
    _schedule(fresh?.$2);
  }

  /// Recarrega depois de [pause] sem mudança nova; [path] é o que o pé diz
  /// que mudou.
  void _schedule(String? path) {
    _wrote = path ?? _wrote;
    _reload?.cancel();
    _reload = Timer(pause, () {
      final wrote = _wrote;
      _wrote = null;
      unawaited(_reloadPage(file: wrote));
    });
  }

  /// O par (agente, arquivo) gravado por último entre [entries].
  static (String, String)? _latest(
    Iterable<MapEntry<(String, String), (DateTime?, int, int)>> entries,
  ) {
    MapEntry<(String, String), (DateTime?, int, int)>? best;
    for (final e in entries) {
      final at = e.value.$1;
      final bestAt = best?.value.$1;
      if (best == null ||
          (at != null && (bestAt == null || at.isAfter(bestAt)))) {
        best = e;
      }
    }
    return best?.key;
  }

  Future<void> _reloadPage({String? file}) async {
    if (isClosed) return;
    _emit(
      console: const [],
      reloaded: (at: _now(), file: file),
      situation: _Situation.browsing,
    );
    await controller.reload();
  }

  /// ⌘R e o botão.
  Future<void> reload() => _reloadPage();

  Future<void> back() => controller.goBack();

  /// O endereço digitado na barra: sem esquema, `http://`.
  Future<void> go(String typed) async {
    final target = normalizeUrl(typed);
    if (target == null) return;
    _emit(console: const [], situation: _Situation.browsing);
    await controller.load(target);
  }

  /// "Escolher elemento": liga o modo (o realce segue o mouse na página) ou,
  /// ligado ou com um escolhido, volta à navegação.
  Future<void> togglePick() async {
    if (state is WebBrowsing) {
      _emit(situation: _Situation.picking);
      await controller.evaluate('window.__egeon && window.__egeon.pick(true)');
    } else {
      await cancelPick();
    }
  }

  Future<void> cancelPick() async {
    _emit(situation: _Situation.browsing);
    await controller.evaluate('window.__egeon && window.__egeon.pick(false)');
  }

  void _emitPicked(PickedElement element) {
    emit(
      WebPicked(
        element,
        url: url,
        page: state.page,
        console: state.console,
        reloaded: state.reloaded,
        agent: state.agent,
      ),
    );
  }

  void _emit({
    WebPageState? page,
    List<ConsoleEntry>? console,
    ({DateTime at, String? file})? reloaded,
    String? agent,
    _Situation? situation,
  }) {
    if (isClosed) return;
    final current = state;
    final p = page ?? current.page;
    final c = console ?? current.console;
    final r = reloaded ?? current.reloaded;
    final a = agent ?? current.agent;
    final next =
        situation ??
        switch (current) {
          WebBrowsing() => _Situation.browsing,
          WebPicking() => _Situation.picking,
          WebPicked() => null,
        };
    emit(switch ((next, current)) {
      (_Situation.browsing, _) => WebBrowsing(
        url: url,
        page: p,
        console: c,
        reloaded: r,
        agent: a,
      ),
      (_Situation.picking, _) => WebPicking(
        url: url,
        page: p,
        console: c,
        reloaded: r,
        agent: a,
      ),
      (null, WebPicked(:final element)) => WebPicked(
        element,
        url: url,
        page: p,
        console: c,
        reloaded: r,
        agent: a,
      ),
      (null, _) => WebBrowsing(
        url: url,
        page: p,
        console: c,
        reloaded: r,
        agent: a,
      ),
    });
  }

  @override
  Future<void> close() async {
    _reload?.cancel();
    await _pages?.cancel();
    await _messages?.cancel();
    await _boards?.cancel();
    await _document?.cancel();
    controller.dispose();
    return super.close();
  }
}

/// O caminho absoluto de [path], relativo à raiz [root] da bancada.
String fileIn(String root, String path) =>
    root.endsWith('/') ? '$root$path' : '$root/$path';

/// O que se escreveu na barra, como endereço: `localhost:5173` vira
/// `http://localhost:5173`; texto sem cara de endereço, `null`.
String? normalizeUrl(String typed) {
  final text = typed.trim();
  if (text.isEmpty || text.contains(' ')) return null;
  final withScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text)
      ? text
      : 'http://$text';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || uri.host.isEmpty) return null;
  if (!(uri.isScheme('http') || uri.isScheme('https'))) return null;
  return withScheme;
}
