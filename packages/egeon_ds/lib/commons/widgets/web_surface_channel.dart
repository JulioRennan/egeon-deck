import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'web_surface.dart';

/// A página nativa pelo plugin próprio do runner (`macos/Runner/Web`, e os
/// `WebPages` do celular): uma
/// `WKWebView` com o data store do perfil (cookies e bancada isolados, como no
/// legado) e captura em PNG — as duas coisas que o pacote
/// `webview_flutter_wkwebview` não dá.
///
/// Só quem monta a fábrica (`main.dart`/casca) importa este arquivo.
WebSurfaceController createChannelWebSurfaceController({
  required String profile,
  required String profileId,
}) => ChannelWebSurface(profile: profile, profileId: profileId);

class ChannelWebSurface implements WebSurfaceController {
  ChannelWebSurface({
    required this.profile,
    required this.profileId,
    this.extra = const {},
  }) {
    _ready = _create();
  }

  static const _channel = MethodChannel('egeon/web');
  static const viewType = 'egeon/web-view';
  static final _live = <int, ChannelWebSurface>{};
  static var _handlerInstalled = false;

  /// O nome do perfil e o UUID do data store (do core, `web-profiles.json`).
  final String profile;
  final String profileId;

  /// O que a página do celular pede a mais para nascer.
  final Map<String, Object?> extra;

  late final Future<int> _ready;
  final _states = StreamController<WebPageState>.broadcast();
  final _messages = StreamController<Map<String, Object?>>.broadcast();
  final _crossings = StreamController<String>.broadcast();
  var _disposed = false;

  /// Só existe depois de a página nascer no runner.
  int? _id;

  static void _installHandler() {
    if (_handlerInstalled) return;
    _handlerInstalled = true;
    _channel.setMethodCallHandler((call) async {
      final map = (call.arguments as Map).cast<Object?, Object?>();
      final page = _live[map['id']! as int];
      switch (call.method) {
        case 'state':
          page?._onState(map);
        case 'message':
          page?._onMessage(map['message']);
        case 'crossing':
          if (page != null && !page._disposed) {
            page._crossings.add(map['url']! as String);
          }
      }
    });
  }

  Future<int> _create() async {
    _installHandler();
    final id = (await _channel.invokeMethod<int>('create', {
      'profile': profile,
      'profileId': profileId,
      ...extra,
    }))!;
    if (_disposed) {
      // Soltou antes de a página nascer: não fica vista retida no runner.
      await _channel.invokeMethod<void>('dispose', {'id': id});
    } else {
      _id = id;
      _live[id] = this;
    }
    return id;
  }

  void _onState(Map<Object?, Object?> map) {
    if (_disposed) return;
    _states.add(
      WebPageState(
        url: map['url'] as String? ?? '',
        canGoBack: map['canGoBack'] as bool? ?? false,
        canGoForward: map['canGoForward'] as bool? ?? false,
        loading: map['loading'] as bool? ?? false,
        failed: map['failed'] as bool? ?? false,
      ),
    );
  }

  void _onMessage(Object? message) {
    if (_disposed || message is! Map) return;
    _messages.add({
      for (final e in message.entries)
        if (e.key case final String key) key: e.value,
    });
  }

  @protected
  Future<T?> call<T>(
    String method, [
    Map<String, Object?> args = const {},
  ]) async {
    final id = await _ready;
    if (_disposed) return null;
    return _channel.invokeMethod<T>(method, {'id': id, ...args});
  }

  /// O endereço de uma navegação que a página do celular segurou, por ir do
  /// computador para fora dele ou o contrário.
  Stream<String> get crossings => _crossings.stream;

  @override
  Stream<WebPageState> get states => _states.stream;

  @override
  Future<void> load(String url) => call<void>('load', {'url': url});

  @override
  Future<void> goBack() => call<void>('goBack');

  @override
  Future<void> goForward() => call<void>('goForward');

  @override
  Future<void> reload() => call<void>('reload');

  /// PNG da página, no tamanho que a vista tem na tela agora.
  @override
  Future<Uint8List?> capture() => call<Uint8List>('snapshot');

  @override
  Stream<Map<String, Object?>> get messages => _messages.stream;

  @override
  Future<void> inspect(String script) =>
      call<void>('inspect', {'script': script});

  @override
  Future<void> evaluate(String script) =>
      call<void>('evaluate', {'script': script});

  @override
  Widget buildView(BuildContext context) => FutureBuilder<int>(
    future: _ready,
    builder: (context, snapshot) {
      final id = snapshot.data;
      if (id == null) return const SizedBox.expand();
      final params = {'id': id};
      const codec = StandardMessageCodec();
      // No celular o dedo é da página: rolar nela não disputa com a tela.
      final gestures = {
        Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new),
      };
      return switch (defaultTargetPlatform) {
        TargetPlatform.iOS => UiKitView(
          viewType: viewType,
          creationParams: params,
          creationParamsCodec: codec,
          gestureRecognizers: gestures,
        ),
        TargetPlatform.android => AndroidView(
          viewType: viewType,
          creationParams: params,
          creationParamsCodec: codec,
          gestureRecognizers: gestures,
        ),
        _ => AppKitView(
          viewType: viewType,
          creationParams: params,
          creationParamsCodec: codec,
        ),
      };
    },
  );

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_states.close());
    unawaited(_messages.close());
    unawaited(_crossings.close());
    final id = _id;
    // Ainda nascendo: quem solta é o `_create`, assim que o id chegar.
    if (id == null) return;
    _live.remove(id);
    unawaited(_channel.invokeMethod<void>('dispose', {'id': id}));
  }
}
