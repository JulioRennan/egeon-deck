import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Onde a página está agora: o endereço e o que a navegação permite.
class WebPageState {
  const WebPageState({
    required this.url,
    this.canGoBack = false,
    this.canGoForward = false,
    this.loading = false,
  });

  final String url;
  final bool canGoBack;
  final bool canGoForward;
  final bool loading;
}

/// Há página nativa nesta plataforma. Por ora só o macOS (`WKWebView`, no
/// runner); no Windows e no Linux a prévia web diz que ainda não há.
bool get hasWebSurface => defaultTargetPlatform == TargetPlatform.macOS;

/// A fábrica da página nativa: o nome do perfil e o UUID do data store dele.
typedef WebSurfaceFactory = WebSurfaceController Function(
  String profile,
  String profileId,
);

/// Uma página web de verdade, por trás de uma interface: quem usa (o nó web)
/// não conhece a biblioteca nativa. A implementação por plataforma entra pela
/// fábrica quando existir; os testes usam um falso.
abstract interface class WebSurfaceController {
  /// A cada navegação e a cada commit.
  Stream<WebPageState> get states;

  Future<void> load(String url);

  /// Abre o arquivo local [path] (absoluto) com leitura liberada para a pasta
  /// [readAccess]: o CSS, o JS e as imagens relativos da página carregam.
  Future<void> loadFile(String path, {required String readAccess});

  Future<void> goBack();

  Future<void> goForward();

  Future<void> reload();

  /// A página como PNG, para o modo congelado; `null` se não há o que capturar.
  Future<Uint8List?> capture();

  /// O que a página manda pelo script de [inspect]
  /// (`window.webkit.messageHandlers.egeon.postMessage`).
  Stream<Map<String, Object?>> get messages;

  /// Põe [script] no começo de toda página que carregar daqui em diante e o
  /// roda já na atual: a prévia web o usa para o console e o "escolher
  /// elemento". O nó web do canvas não chama: a página dele fica intocada.
  Future<void> inspect(String script);

  /// Roda [script] na página, sem esperar resposta.
  Future<void> evaluate(String script);

  /// A vista nativa, para o modo ao vivo.
  Widget buildView(BuildContext context);

  void dispose();
}

/// Mostra a página. Ao vivo ([live]) é a vista nativa na posição do widget;
/// senão, a última captura — que acompanha a transformação do canvas, coisa
/// que uma vista nativa não faz.
class WebSurface extends StatefulWidget {
  const WebSurface({required this.controller, required this.live, super.key});

  final WebSurfaceController controller;
  final bool live;

  @override
  State<WebSurface> createState() => _WebSurfaceState();
}

class _WebSurfaceState extends State<WebSurface> {
  Uint8List? _frozen;

  @override
  void initState() {
    super.initState();
    if (!widget.live) unawaited(_freeze());
  }

  @override
  void didUpdateWidget(WebSurface old) {
    super.didUpdateWidget(old);
    // Ao sair do ao vivo, tira a foto antes que a vista nativa suma; a foto
    // anterior fica na tela até a nova chegar.
    if (old.live && !widget.live) unawaited(_freeze());
  }

  Future<void> _freeze() async {
    final image = await widget.controller.capture();
    if (!mounted || image == null) return;
    setState(() => _frozen = image);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.live) return widget.controller.buildView(context);
    final frozen = _frozen;
    if (frozen == null) return const SizedBox.expand();
    return Image.memory(frozen, fit: BoxFit.fill, gaplessPlayback: true);
  }
}
