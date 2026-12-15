import '../../../../core/domain/repository/web_previews.dart';

/// Os endereços que pediram prévia web nesta bancada de fora do editor (o
/// ⌥-clique no chat), com o agente do link.
class WebPreviewRequests {
  const WebPreviewRequests(this._previews, this.workbenchId);

  final WebPreviews _previews;
  final String workbenchId;

  /// O pedido que já esperava e cada um que chegar.
  Stream<WebPreviewRequest> requests() => Stream.multi((out) {
    void deliver() {
      if (_previews.take(workbenchId) case final request?) out.add(request);
    }

    deliver();
    final sub = _previews.asked
        .where((bench) => bench == workbenchId)
        .listen((_) => deliver());
    out.onCancel = sub.cancel;
  });
}
