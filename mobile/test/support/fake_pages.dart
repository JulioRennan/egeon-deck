import 'dart:async';
import 'dart:typed_data';

import 'package:egeon_client/features/preview/domain/errors/preview_error.dart';
import 'package:egeon_ds/commons/widgets/web_surface.dart';
import 'package:egeon_mobile/core/domain/repository/computer_pages.dart';
import 'package:flutter/widgets.dart';

/// Uma página nativa de mentira: guarda o que lhe pediram e conta o que o teste
/// mandar.
class FakePage implements WebSurfaceController {
  final loaded = <String>[];
  final ran = <String>[];
  var reloads = 0;
  var backs = 0;
  var disposed = false;
  final _states = StreamController<WebPageState>.broadcast();
  final _messages = StreamController<Map<String, Object?>>.broadcast();
  final crossings = StreamController<String>.broadcast();

  void at(
    String url, {
    bool loading = false,
    bool canGoBack = false,
    bool failed = false,
  }) => _states.add(
    WebPageState(
      url: url,
      loading: loading,
      canGoBack: canGoBack,
      failed: failed,
    ),
  );

  void say(Map<String, Object?> message) => _messages.add(message);

  void pick([String id = 'finalizar']) => say({
    'type': 'pick',
    'label': 'button.principal',
    'selector': 'button#$id.principal',
    'html': '<button id="$id" class="principal">Finalizar</button>',
  });

  @override
  Stream<WebPageState> get states => _states.stream;

  @override
  Stream<Map<String, Object?>> get messages => _messages.stream;

  @override
  Future<void> inspect(String script) async {}

  @override
  Future<void> evaluate(String script) async => ran.add(script);

  @override
  Future<void> load(String url) async => loaded.add(url);

  @override
  Future<void> goBack() async => backs++;

  @override
  Future<void> goForward() async {}

  @override
  Future<void> reload() async => reloads++;

  @override
  Future<Uint8List?> capture() async => null;

  @override
  Widget buildView(BuildContext context) => const ColoredBox(
    key: ValueKey('native-page'),
    color: Color(0xFFFFFFFF),
    child: SizedBox.expand(),
  );

  @override
  void dispose() => disposed = true;
}

/// O acesso ao computador, de mentira.
class FakePages implements ComputerPages {
  final made = <FakePage>[];

  /// O que se pediu para abrir, e quantas vezes se fechou.
  final opened = <String>[];
  var closes = 0;
  var renews = 0;
  Object? holder;
  PreviewError? refusal;
  Completer<void>? hold;
  final back = StreamController<void>.broadcast();

  FakePage get page => made.last;

  @override
  Future<bool> reaches = Future.value(true);

  @override
  Future<WebSurfaceController> create() async {
    made.add(FakePage());
    return page;
  }

  @override
  Stream<String> crossings(WebSurfaceController page) =>
      (page as FakePage).crossings.stream;

  @override
  Future<String> open(Object holder, String bench, String tab) async {
    this.holder = holder;
    opened.add(tab);
    await hold?.future;
    if (refusal case final refusal?) throw refusal;
    return tab.startsWith('preview:')
        // Como o computador responde.
        ? 'http://127.0.0.1:4100/${tab.substring('preview:'.length)}'
        : tab;
  }

  @override
  void close(Object holder) {
    if (this.holder != holder) return;
    this.holder = null;
    closes++;
  }

  @override
  Stream<void> get returns => back.stream;

  @override
  Future<void> renew(WebSurfaceController page) async => renews++;
}
