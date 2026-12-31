import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Onde a página está agora: o endereço e o que a navegação permite.
class WebPageState {
  const WebPageState({
    required this.url,
    this.canGoBack = false,
    this.canGoForward = false,
    this.loading = false,
    this.failed = false,
  });

  final String url;
  final bool canGoBack;
  final bool canGoForward;
  final bool loading;

  /// A última navegação não chegou a página nenhuma. Só o celular conta.
  final bool failed;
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
    if (widget.live) {
      return NativeWebArea(child: widget.controller.buildView(context));
    }
    final frozen = _frozen;
    if (frozen == null) return const SizedBox.expand();
    return Image.memory(frozen, fit: BoxFit.fill, gaplessPlayback: true);
  }
}

/// Onde há página nativa ao vivo na janela, em coordenadas globais. O motor
/// do macOS tira da página o clique, a rolagem e o arrasto da barra em toda
/// área que a Flutter pinta por cima dela; quem pinta sobre o conteúdo (o
/// brilho da bancada) deixa esses retângulos de fora.
final ValueNotifier<List<Rect>> nativeWebRects = ValueNotifier(const []);

/// Marca o filho como área de página nativa: publica o retângulo global dele
/// em [nativeWebRects] enquanto estiver montado.
class NativeWebArea extends SingleChildRenderObjectWidget {
  const NativeWebArea({required super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderNativeWebArea();
}

class _RenderNativeWebArea extends RenderProxyBox {
  static final _areas = <_RenderNativeWebArea, Rect>{};
  static var _pending = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final rect = MatrixUtils.transformRect(
      getTransformTo(null),
      Offset.zero & size,
    );
    if (_areas[this] != rect) {
      _areas[this] = rect;
      _publish();
    }
  }

  @override
  void detach() {
    if (_areas.remove(this) != null) _publish();
    super.detach();
  }

  // Fora da pintura: quem ouve repinta, e isso não pode ocorrer no meio dela.
  static void _publish() {
    if (_pending) return;
    _pending = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _pending = false;
      final next = _areas.values.toList();
      if (!listEquals(next, nativeWebRects.value)) nativeWebRects.value = next;
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }
}
