import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/web_surface.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../domain/entities/files_board.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/usecase/serve_file.dart';
import '../../domain/usecase/watch_files.dart';

part 'web_preview_state.dart';

/// O perfil da prévia num core que não manda o `webProfile` da bancada: um
/// data store só dela, sem o login dos nós web.
const webPreviewProfile = 'prévia';
const webPreviewProfileId = '4e7c9a52-1d3b-4f86-a0e2-9b5c7d1e3f48';

/// A prévia web de uma aba (decisão 98): dona da página nativa, do console e
/// do "escolher elemento", e recarrega a página quando um agente da bancada
/// grava um arquivo (as mudanças de `files/<bancada>`), depois de [pause].
/// Com [file], a página é o `.html` da bancada (`preview:<caminho>`), servido
/// por HTTP pelo core (decisão 99): quem recarrega é o script do servidor, a
/// cada mudança sob a raiz.
class WebPreviewCubit extends Cubit<WebPreviewState> {
  WebPreviewCubit({
    required this.workbenchId,
    required this.url,
    required this._script,
    required this._create,
    required WatchFilesBoard watch,
    this._serve,
    this.file,
    this.opener,
    this.pause = const Duration(milliseconds: 300),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       super(WebBrowsing(url: url, agent: opener)) {
    _boards = watch(workbenchId).listen(
      _onBoard,
      onError: (Object error) {
        if (error is! FilesError) throw error;
        // Sem quadro, a página abre mesmo assim, no perfil próprio.
        _mount(null);
      },
    );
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

  final WebSurfaceFactory _create;
  final String _script;
  final ServeFile? _serve;

  /// A página nativa, que o widget mostra: nasce com o primeiro quadro, que
  /// traz o perfil (logado) em que ela abre.
  WebSurfaceController? get controller => _controller;
  WebSurfaceController? _controller;

  StreamSubscription<WebPageState>? _pages;
  StreamSubscription<Map<String, Object?>>? _messages;
  StreamSubscription<FilesBoard>? _boards;
  Timer? _reload;

  /// O que cada agente mudou em cada arquivo no último quadro: o que muda de
  /// um quadro ao outro é gravação nova.
  Map<(String, String), (DateTime?, int, int)>? _seen;
  String _root = '';
  String? _wrote;

  void _mount(WebProfile? profile) {
    if (_controller != null || isClosed) return;
    final controller = _controller = profile == null
        ? _create(webPreviewProfile, webPreviewProfileId)
        : _create(profile.name, profile.id);
    _pages = controller.states.listen(_onPage);
    _messages = controller.messages.listen(_onMessage);
    _emit();
    unawaited(_start(controller, _script, _serve));
  }

  Future<void> _start(
    WebSurfaceController controller,
    String script,
    ServeFile? serve,
  ) async {
    await controller.inspect(script);
    final path = file;
    if (path == null) return controller.load(url);
    if (serve == null) return;
    try {
      final served = await serve(workbenchId, path);
      if (isClosed) return;
      await controller.load(served);
    } on FilesError catch (error) {
      // A recusa do core (fora da raiz, sumiu) fica no console da aba.
      _emit(
        console: [
          ...state.console,
          ConsoleEntry(
            level: ConsoleLevel.error,
            text: switch (error) {
              FilesRefused(:final message) => message,
              _ => 'O core não serviu $path.',
            },
            at: _now(),
          ),
        ],
      );
    }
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
    _mount(board.webProfile);
    final now = {
      for (final c in board.changes)
        for (final f in c.files) (c.node, f.path): (f.at, f.added, f.removed),
    };
    // O `.html` servido recarrega pelo script do servidor: o quadro só dá a
    // raiz (o arquivo do elemento escolhido).
    if (file != null) return;
    final seen = _seen;
    _seen = now;
    if (seen == null) {
      // O quadro de antes de a aba abrir: quem salvou por último é quem a
      // barra promete seguir, mas não é motivo de recarregar.
      final last = _latest(now.entries);
      if (last != null && opener == null) _emit(agent: last.$1);
      return;
    }
    final fresh = _latest(now.entries.where((e) => seen[e.key] != e.value));
    if (fresh == null) return;
    _emit(agent: opener ?? fresh.$1);
    _schedule(fresh.$2);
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
    await _controller?.reload();
  }

  /// ⌘R e o botão.
  Future<void> reload() => _reloadPage();

  Future<void> back() async => _controller?.goBack();

  /// O endereço digitado na barra: sem esquema, `http://`.
  Future<void> go(String typed) async {
    final target = normalizeUrl(typed);
    if (target == null) return;
    _emit(console: const [], situation: _Situation.browsing);
    await _controller?.load(target);
  }

  /// "Escolher elemento": liga o modo (o realce segue o mouse na página) ou,
  /// ligado ou com um escolhido, volta à navegação.
  Future<void> togglePick() async {
    if (state is WebBrowsing) {
      _emit(situation: _Situation.picking);
      await _controller?.evaluate('window.__egeon && window.__egeon.pick(true)');
    } else {
      await cancelPick();
    }
  }

  Future<void> cancelPick() async {
    _emit(situation: _Situation.browsing);
    await _controller?.evaluate('window.__egeon && window.__egeon.pick(false)');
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
    _controller?.dispose();
    return super.close();
  }
}

/// O que se escreveu na barra, como endereço: `localhost:5173` vira
/// `http://localhost:5173`, e `claude.ai/…` ou `figma.com/…`, `https://`
/// (o servidor da máquina e da rede local não tem certificado); texto sem cara
/// de endereço, `null`.
String? normalizeUrl(String typed) {
  final text = typed.trim();
  if (text.isEmpty || text.contains(' ')) return null;
  final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(text);
  var withScheme = hasScheme ? text : 'http://$text';
  final uri = Uri.tryParse(withScheme);
  if (uri == null || uri.host.isEmpty) return null;
  if (!(uri.isScheme('http') || uri.isScheme('https'))) return null;
  if (!hasScheme && !_isLocalHost(uri.host)) withScheme = 'https://$text';
  return withScheme;
}

bool _isLocalHost(String host) {
  final h = host.toLowerCase();
  if (h == 'localhost' || h.endsWith('.localhost') || h.endsWith('.local')) {
    return true;
  }
  if (h == '::1' || h == '[::1]' || h == '0.0.0.0') return true;
  final ip = h.split('.').map(int.tryParse).toList();
  if (ip.length != 4 || ip.contains(null)) return false;
  final [a!, b!, _, _] = ip;
  return a == 127 ||
      a == 10 ||
      (a == 192 && b == 168) ||
      (a == 172 && b >= 16 && b <= 31);
}
