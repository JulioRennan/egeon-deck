import 'dart:async';

/// Um pedido de prévia web: o endereço e o agente do link clicado.
typedef WebPreviewRequest = ({String url, String? opener});

/// A prévia web pedida de fora do editor (decisão 98): o ⌥-clique num link
/// `localhost` do chat abre a página ao lado. O editor da bancada pode não
/// estar montado: o pedido espera aqui. Quem abriu vai no layout
/// (`openedBy`), como o core faz no ⌥⌘-clique do terminal.
class WebPreviews {
  final _pending = <String, WebPreviewRequest>{};
  final _asked = StreamController<String>.broadcast(sync: true);

  /// A bancada que recebeu um pedido.
  Stream<String> get asked => _asked.stream;

  void ask(String workbenchId, String url, {String? opener}) {
    _pending[workbenchId] = (url: url, opener: opener);
    _asked.add(workbenchId);
  }

  /// O pedido para a bancada, dado por atendido.
  WebPreviewRequest? take(String workbenchId) => _pending.remove(workbenchId);
}

/// Endereço de servidor local (`localhost`, `127.0.0.1`, `0.0.0.0`, `[::1]`),
/// o que o ⌥-clique abre na prévia em vez do navegador.
bool isLocalUrl(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
    return false;
  }
  return const {'localhost', '127.0.0.1', '0.0.0.0', '::1'}.contains(uri.host);
}
