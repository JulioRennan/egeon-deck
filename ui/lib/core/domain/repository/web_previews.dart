import 'dart:async';

/// A prévia web pedida de fora do editor (decisão 98): o ⌥-clique num link
/// `localhost` do chat abre a página ao lado. O editor da bancada pode não
/// estar montado: o pedido espera aqui. Guarda também quem abriu cada
/// endereço, para o card desse agente mostrar "localhost:5173 aberto à
/// direita".
class WebPreviews {
  final _pending = <String, String>{};
  final _openers = <(String, String), String>{};
  final _asked = StreamController<String>.broadcast(sync: true);

  /// A bancada que recebeu um pedido.
  Stream<String> get asked => _asked.stream;

  void ask(String workbenchId, String url, {String? opener}) {
    _pending[workbenchId] = url;
    if (opener != null) _openers[(workbenchId, url)] = opener;
    _asked.add(workbenchId);
  }

  /// O endereço pedido para a bancada, dado por atendido.
  String? take(String workbenchId) => _pending.remove(workbenchId);

  /// O agente que abriu [url] nesta bancada, se foi um.
  String? openerOf(String workbenchId, String url) =>
      _openers[(workbenchId, url)];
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
