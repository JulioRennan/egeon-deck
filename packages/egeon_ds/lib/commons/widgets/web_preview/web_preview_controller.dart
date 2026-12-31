import 'dart:async';

import 'package:flutter/foundation.dart';

import '../web_surface.dart';
import 'web_page.dart';

/// "Escolher elemento": desligado, ligado (o realce segue o mouse) ou com
/// um elemento escolhido.
sealed class WebPick {
  const WebPick();
}

final class WebPickOff extends WebPick {
  const WebPickOff();
}

final class WebPickArmed extends WebPick {
  const WebPickArmed();
}

final class WebPickChosen extends WebPick {
  const WebPickChosen(this.element);

  final PickedElement element;
}

/// O que a prévia web mostra: a página ([page], nula antes de ela dizer onde
/// está), o console desde a última carga, a última recarga e o "escolher
/// elemento".
class WebPreviewValue {
  const WebPreviewValue({
    required this.url,
    this.page,
    this.console = const [],
    this.reloaded,
    this.pick = const WebPickOff(),
  });

  /// O endereço com que a prévia abriu.
  final String url;
  final WebPageState? page;
  final List<ConsoleEntry> console;
  final ({DateTime at, String? file})? reloaded;
  final WebPick pick;

  int get warnings => console.where((e) => e.level == ConsoleLevel.warn).length;
  int get errors => console.where((e) => e.level == ConsoleLevel.error).length;

  /// O endereço que a barra mostra: onde a página está, senão o de abertura.
  String get shownUrl => switch (page?.url) {
    final at? when at.isNotEmpty => at,
    _ => url,
  };
}

/// A página de uma prévia web e o que ela conta: o console, a última
/// recarga e o elemento escolhido. Quem monta a prévia cria a página
/// nativa (com o perfil que quiser) e a entrega a [attach]; a partir dali,
/// o controller é dono dela e a fecha no [dispose].
class WebPreviewController extends ChangeNotifier {
  WebPreviewController({
    required String url,
    required this._script,
    this.root = '',
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       _value = WebPreviewValue(url: url);

  final String _script;
  final DateTime Function() _now;

  /// A raiz contra a qual o arquivo do elemento escolhido fica relativo.
  String root;

  WebPreviewValue get value => _value;
  WebPreviewValue _value;

  /// A página nativa, depois de [attach].
  WebSurfaceController? get surface => _surface;
  WebSurfaceController? _surface;

  Future<void>? _ready;
  String? _pending;
  StreamSubscription<WebPageState>? _pages;
  StreamSubscription<Map<String, Object?>>? _messages;
  final _entries = StreamController<ConsoleEntry>.broadcast(sync: true);
  var _disposed = false;

  /// Cada aviso ou erro do console, quando chega.
  Stream<ConsoleEntry> get entries => _entries.stream;

  /// Põe a página nativa: o script entra antes da primeira carga.
  void attach(WebSurfaceController surface) {
    if (_surface != null || _disposed) return;
    _surface = surface;
    _pages = surface.states.listen(_onPage);
    _messages = surface.messages.listen(_onMessage);
    _ready = surface.inspect(_script);
    notifyListeners();
    if (_pending case final url?) {
      _pending = null;
      unawaited(load(url));
    }
  }

  /// Carrega [url]; antes de [attach], quando a página chegar.
  Future<void> load(String url) async {
    final surface = _surface;
    if (surface == null) {
      _pending = url;
      return;
    }
    await _ready;
    if (_disposed) return;
    await surface.load(url);
  }

  /// ⌘R e o botão; [file] é o que o pé diz que mudou.
  Future<void> reload({String? file}) async {
    if (_disposed) return;
    _set(console: const [], reloaded: (at: _now(), file: file), pick: _off);
    await _surface?.reload();
  }

  Future<void> back() async => _surface?.goBack();

  /// O endereço digitado na barra ([normalizeUrl]).
  Future<void> go(String typed) async {
    final target = normalizeUrl(typed);
    if (target == null || _disposed) return;
    _set(console: const [], pick: _off);
    await load(target);
  }

  /// Liga o "escolher elemento" ou, ligado ou com um escolhido, volta à
  /// navegação.
  Future<void> togglePick() async {
    if (_value.pick is WebPickOff) {
      _set(pick: const WebPickArmed());
      await _surface?.evaluate('window.__egeon && window.__egeon.pick(true)');
    } else {
      await cancelPick();
    }
  }

  Future<void> cancelPick() async {
    _set(pick: _off);
    await _surface?.evaluate('window.__egeon && window.__egeon.pick(false)');
  }

  /// Uma linha de quem monta a prévia no console (a recusa de servir).
  void report(ConsoleLevel level, String text) =>
      _log(ConsoleEntry(level: level, text: text, at: _now()));

  static const _off = WebPickOff();

  void _onPage(WebPageState page) {
    if (_disposed) return;
    final fresh = page.url != _value.page?.url;
    _set(page: page, console: fresh ? const [] : null);
  }

  void _onMessage(Map<String, Object?> message) {
    if (_disposed) return;
    switch (message['type']) {
      case 'console':
        _log(
          ConsoleEntry(
            level: message['level'] == 'error'
                ? ConsoleLevel.error
                : ConsoleLevel.warn,
            text: message['text'] as String? ?? '',
            at: _now(),
          ),
        );
      case 'pick':
        _set(
          pick: WebPickChosen(PickedElement.fromMessage(message, root: root)),
        );
      case 'pickCancel':
        _set(pick: _off);
    }
  }

  void _log(ConsoleEntry entry) {
    if (_disposed) return;
    // A lista é para ler, não um log: fica com o fim.
    final kept = [..._value.console, entry];
    _set(console: kept.length > 200 ? kept.sublist(kept.length - 200) : kept);
    _entries.add(entry);
  }

  void _set({
    WebPageState? page,
    List<ConsoleEntry>? console,
    ({DateTime at, String? file})? reloaded,
    WebPick? pick,
  }) {
    if (_disposed) return;
    _value = WebPreviewValue(
      url: _value.url,
      page: page ?? _value.page,
      console: console ?? _value.console,
      reloaded: reloaded ?? _value.reloaded,
      pick: pick ?? _value.pick,
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_pages?.cancel());
    unawaited(_messages?.cancel());
    unawaited(_entries.close());
    _surface?.dispose();
    super.dispose();
  }
}
