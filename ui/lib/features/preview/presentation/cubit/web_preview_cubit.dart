import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/web_preview/web_preview_controller.dart';
import '../../../../commons/widgets/web_preview/web_page.dart';
import '../../../../commons/widgets/web_surface.dart';
import '../../domain/entities/preview_bench.dart';
import '../../domain/errors/preview_error.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../domain/usecase/quote_preview.dart';
import '../../domain/usecase/serve_preview.dart';
import '../../domain/usecase/watch_preview.dart';

part 'web_preview_state.dart';

/// O perfil da prévia num core que não manda o `webProfile` da bancada: um
/// data store só dela, sem o login dos nós web.
const webPreviewProfile = 'prévia';
const webPreviewProfileId = '4e7c9a52-1d3b-4f86-a0e2-9b5c7d1e3f48';

/// A prévia web de uma aba (decisão 98). A página, o console e o "escolher
/// elemento" são do [preview]; a aba põe a página no perfil da bancada e a
/// recarrega quando um agente grava um arquivo (as mudanças de
/// `files/<bancada>`), depois de [pause]. Com [file], a página é o `.html`
/// da bancada (`preview:<caminho>`), servido por HTTP pelo core (decisão 99):
/// quem recarrega é o script do servidor, a cada mudança sob a raiz.
class WebPreviewCubit extends Cubit<WebPreviewState> {
  WebPreviewCubit({
    required this.workbenchId,
    required this.url,
    required String script,
    required this._create,
    required WatchPreviewBench watch,
    this._serve,
    this._quote,
    this.file,
    this.opener,
    this.pause = const Duration(milliseconds: 300),
    DateTime Function()? now,
  }) : preview = WebPreviewController(url: url, script: script, now: now),
       _agent = opener,
       super(WebBrowsing(url: url, agent: opener)) {
    preview.addListener(_sync);
    _boards = watch(workbenchId).listen(
      _onBoard,
      onError: (Object error) {
        if (error is! PreviewError) throw error;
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

  /// A página e o que ela conta, que o widget mostra.
  final WebPreviewController preview;

  final WebSurfaceFactory _create;
  final ServePreview? _serve;
  final QuotePreview? _quote;

  /// A página nativa: nasce com o primeiro quadro, que traz o perfil
  /// (logado) em que ela abre.
  WebSurfaceController? get controller => preview.surface;

  StreamSubscription<PreviewBench>? _boards;
  Timer? _reload;
  String? _agent;
  String? _profileId;

  /// O que cada agente mudou em cada arquivo no último quadro: o que muda de
  /// um quadro ao outro é gravação nova.
  Map<(String, String), (DateTime?, int, int)>? _seen;
  String? _wrote;

  void _mount(PreviewProfile? profile) {
    if (preview.surface != null || isClosed) return;
    _profileId = profile?.id ?? webPreviewProfileId;
    preview.attach(
      profile == null
          ? _create(webPreviewProfile, webPreviewProfileId)
          : _create(profile.name, profile.id),
    );
    _sync();
    unawaited(_open());
  }

  Future<void> _open() async {
    final path = file;
    if (path == null) return preview.load(url);
    final serve = _serve;
    if (serve == null) return;
    try {
      final served = await serve(workbenchId, path);
      if (isClosed) return;
      await preview.load(served);
    } on PreviewError catch (error) {
      if (isClosed) return;
      // A recusa do core (fora da raiz, sumiu) fica no console da aba.
      preview.report(ConsoleLevel.error, switch (error) {
        PreviewRefused(:final message) => message,
        _ => 'O core não serviu $path.',
      });
    }
  }

  void _onBoard(PreviewBench board) {
    if (isClosed) return;
    preview.root = board.root;
    _mount(board.profile);
    final now = {
      for (final w in board.writes)
        (w.node, w.path): (w.at, w.added, w.removed),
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
      if (last != null && opener == null) _follow(last.$1);
      return;
    }
    final fresh = _latest(now.entries.where((e) => seen[e.key] != e.value));
    if (fresh == null) return;
    _follow(opener ?? fresh.$1);
    _schedule(fresh.$2);
  }

  void _follow(String agent) {
    _agent = agent;
    _sync();
  }

  /// Recarrega depois de [pause] sem mudança nova; [path] é o que o pé diz
  /// que mudou.
  void _schedule(String? path) {
    _wrote = path ?? _wrote;
    _reload?.cancel();
    _reload = Timer(pause, () {
      final wrote = _wrote;
      _wrote = null;
      if (!isClosed) unawaited(preview.reload(file: wrote));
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

  /// ⌘R e o botão.
  Future<void> reload() => preview.reload();

  Future<void> back() => preview.back();

  /// O endereço digitado na barra: sem esquema, `http://`.
  Future<void> go(String typed) => preview.go(typed);

  Future<void> togglePick() => preview.togglePick();

  Future<void> cancelPick() => preview.cancelPick();

  void _sync() {
    if (isClosed) return;
    final v = preview.value;
    emit(switch (v.pick) {
      WebPickOff() => WebBrowsing(
        url: url,
        page: v.page,
        console: v.console,
        reloaded: v.reloaded,
        agent: _agent,
        profileId: _profileId,
      ),
      WebPickArmed() => WebPicking(
        url: url,
        page: v.page,
        console: v.console,
        reloaded: v.reloaded,
        agent: _agent,
        profileId: _profileId,
      ),
      WebPickChosen(:final element) => WebPicked(
        element,
        url: url,
        page: v.page,
        console: v.console,
        reloaded: v.reloaded,
        agent: _agent,
        profileId: _profileId,
      ),
    });
  }

  /// "Citar no composer": o elemento escolhido vira chip no chat.
  void cite(MessageQuote quote) => _quote?.cite(quote);

  /// "Mandar para": o chip e o agente no Para do composer.
  void sendTo(String node, MessageQuote quote) => _quote?.sendTo(node, quote);

  @override
  Future<void> close() async {
    _reload?.cancel();
    await _boards?.cancel();
    preview
      ..removeListener(_sync)
      ..dispose();
    return super.close();
  }
}
