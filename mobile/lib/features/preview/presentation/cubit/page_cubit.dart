import 'dart:async';

import 'package:egeon_client/features/preview/domain/entities/preview_bench.dart';
import 'package:egeon_client/features/preview/domain/entities/preview_file.dart';
import 'package:egeon_client/features/preview/domain/entities/preview_source.dart';
import 'package:egeon_client/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_client/features/preview/domain/usecase/watch_preview.dart';
import 'package:egeon_ds/commons/widgets/web_preview/web_page.dart';
import 'package:egeon_ds/commons/widgets/web_preview/web_preview_controller.dart';
import 'package:egeon_ds/commons/widgets/web_surface.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/domain/repository/computer_pages.dart';

part 'page_state.dart';

/// A página de uma aba, aberta no celular (decisão 153). Um site público abre
/// direto; o `localhost` e o `.html` da bancada vêm do computador, com as portas
/// dele abertas só enquanto a página existir.
class PageCubit extends Cubit<PageState> {
  PageCubit({
    required this.bench,
    required this.tab,
    required this._pages,
    required WatchPreviewBench watch,
    required String script,
    this.pause = const Duration(milliseconds: 300),
  }) : preview = WebPreviewController(url: tab, script: script),
       super(const PageOpening()) {
    preview.addListener(_derive);
    _boards = watch(bench).listen(
      _onBoard,
      // Sem saber quem grava, a página abre do mesmo jeito.
      onError: (Object error) {
        if (error is! PreviewError) throw error;
      },
    );
    _returns = _pages.returns.listen((_) => unawaited(_back()));
    unawaited(_start());
  }

  final String bench;

  /// A aba como o computador a guarda: um endereço ou `preview:<página>.html`.
  final String tab;

  /// Uma rajada de gravações é uma recarga só.
  final Duration pause;
  final WebPreviewController preview;
  final ComputerPages _pages;
  late final StreamSubscription<PreviewBench> _boards;
  late final StreamSubscription<void> _returns;
  StreamSubscription<String>? _crossings;
  final _writes = FreshWrites();
  Timer? _reload;

  /// O que se pediu para ver, e onde isso está.
  late var _target = _plain(tab);
  String? _url;
  String? _why;
  PreviewTouch? _last;
  var _wide = false;
  var _loading = false;

  /// Fora da vista a página não recarrega: gastaria a internet do celular.
  var _seen = false;
  var _stale = false;

  /// A página é um arquivo da bancada: o servidor dela a recarrega sozinho.
  bool get isFile => PreviewSource.of(tab) is PreviewHtml;

  /// O endereço de agora, como se escreve na barra.
  String get address => PreviewSource.webTitle(preview.value.shownUrl);

  Future<void> _start() async {
    final surface = await _pages.create();
    if (isClosed) return surface.dispose();
    _crossings = _pages.crossings(surface).listen((url) => unawaited(go(url)));
    preview.attach(surface);
    await _visit();
  }

  /// O caminho até o computador é um só, e o iPhone só o usa para o nome
  /// `localhost`: pedido a `127.0.0.1` ele procura em si mesmo, sem passar pelo
  /// proxy.
  static String _plain(String url) => url.replaceFirstMapped(
    RegExp(r'^(https?://)(0\.0\.0\.0|127\.0\.0\.1|\[::1\])(?=[:/]|$)'),
    (m) => '${m[1]}localhost',
  );

  bool get _local => isLoopback(_target) || !_target.contains('://');

  /// Falso se [typed] não é um endereço.
  Future<bool> go(String typed) async {
    final target = normalizeUrl(typed);
    if (target == null) return false;
    if (preview.value.pick is! WebPickOff) await preview.cancelPick();
    _target = _plain(target);
    await _visit();
    return true;
  }

  Future<void> _visit() async {
    final target = _target;
    _why = null;
    try {
      final String url;
      if (_local) {
        if (!await _pages.reaches) return _refuse(target, _old);
        url = _plain(await _pages.open(this, bench, target));
      } else {
        _pages.close(this);
        url = target;
      }
      // Fechou, ou pediram outra coisa enquanto o computador respondia.
      if (isClosed) return _pages.close(this);
      if (target != _target) return;
      _url = url;
      _derive();
      await preview.load(url);
    } on PreviewRefused catch (refused) {
      // O computador de antes não conhece o pedido e responde com o nome dele.
      final unknown = refused.message.contains('unknown variant');
      _refuse(target, unknown ? _outdated : refused.message);
    } on PreviewOffline {
      _refuse(
        target,
        'Sem conexão com o computador. A página abre sozinha quando ele voltar.',
      );
    }
  }

  static const _old =
      'Abrir uma página do computador aqui pede o iOS 17 ou mais novo, ou a '
      'WebView do Android em dia.';
  static const _outdated =
      'Atualize o Egeon no computador para abrir as páginas dele aqui.';

  void _refuse(String target, String why) {
    if (isClosed || target != _target) return;
    _why = why;
    _derive();
  }

  /// O computador voltou: abre as portas de novo e, se a página tinha ficado
  /// pela metade, começa outra vez.
  Future<void> _back() async {
    final surface = preview.surface;
    if (surface == null || !_local) return;
    await _pages.renew(surface);
    if (isClosed || !_local) return;
    if (_why != null || _url == null || _failed || _loading) return _visit();
    final target = _target;
    try {
      final url = _plain(await _pages.open(this, bench, target));
      if (isClosed) return _pages.close(this);
      if (target == _target && url != _url) await _visit();
    } on PreviewError {
      // Caiu de novo: a próxima volta tenta outra vez.
    }
  }

  bool get _failed => preview.value.page?.failed ?? false;

  Future<void> reload() {
    // Um link que não abriu: tenta-se ele, e não a página de onde se veio.
    if (_failed && preview.value.shownUrl != _url) {
      _target = _plain(preview.value.shownUrl);
    }
    return _why != null || _failed ? _visit() : preview.reload();
  }

  Future<void> back() => preview.back();

  void widen({required bool on}) {
    _wide = on;
    _applyWidth();
    _derive();
  }

  void _applyWidth() => unawaited(
    preview.surface?.evaluate(
      'window.__egeon && window.__egeon.wide && window.__egeon.wide($_wide)',
    ),
  );

  /// Entrou na vista, ou saiu dela.
  void look({required bool on}) {
    _seen = on;
    if (on && _stale) {
      _stale = false;
      unawaited(preview.reload());
    }
    // O que se escolhia ficou para trás.
    if (!on && preview.value.pick is! WebPickOff) {
      unawaited(preview.cancelPick());
    }
  }

  void _onBoard(PreviewBench board) {
    if (isClosed) return;
    preview.root = board.root;
    final last = _writes.next(board);
    if (last == null) return;
    _last = PreviewTouch(node: last.write.node, at: last.write.at);
    _derive();
    if (!last.fresh || isFile) return;
    _reload?.cancel();
    _reload = Timer(pause, () {
      if (isClosed || _url == null || _why != null) return;
      if (!_seen) {
        _stale = true;
      } else {
        unawaited(reload());
      }
    });
  }

  void _derive() {
    if (isClosed) return;
    final value = preview.value;
    final loading = value.page?.loading ?? false;
    if (_wide && _loading && !loading) _applyWidth();
    _loading = loading;
    final surface = preview.surface;
    emit(switch (_why) {
      final why? => PageRefused(why, last: _last, wide: _wide),
      null when surface == null || _url == null => PageOpening(
        last: _last,
        wide: _wide,
      ),
      null when _failed => PageFailed(
        address,
        local: _local,
        last: _last,
        wide: _wide,
      ),
      null => PageShown(surface!, value, last: _last, wide: _wide),
    });
  }

  @override
  Future<void> close() async {
    _pages.close(this);
    _reload?.cancel();
    await _boards.cancel();
    await _returns.cancel();
    await _crossings?.cancel();
    preview
      ..removeListener(_derive)
      ..dispose();
    return super.close();
  }
}
