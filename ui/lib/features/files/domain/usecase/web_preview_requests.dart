import '../../../../core/domain/repository/web_previews.dart';

/// Os endereços que pediram prévia web nesta bancada, de fora do editor (o
/// ⌥-clique no chat), e quem abriu cada um.
class WebPreviewRequests {
  const WebPreviewRequests(this._previews, this.workbenchId);

  final WebPreviews _previews;
  final String workbenchId;

  /// O pedido que já esperava e cada um que chegar.
  Stream<String> requests() => Stream.multi((out) {
    void deliver() {
      if (_previews.take(workbenchId) case final url?) out.add(url);
    }

    deliver();
    final sub = _previews.asked
        .where((bench) => bench == workbenchId)
        .listen((_) => deliver());
    out.onCancel = sub.cancel;
  });

  /// Quem abriu [url]; aberta de dentro do editor (⌘P, a barra), ninguém.
  String? openerOf(String url) => _previews.openerOf(workbenchId, url);
}
