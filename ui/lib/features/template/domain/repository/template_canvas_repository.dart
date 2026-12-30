import 'dart:ui';

import '../../../canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/canvas/domain/errors/canvas_error.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import '../entities/template_board.dart';
import '../errors/template_error.dart';
import 'template_repository.dart';

/// O template aberto visto como um canvas: a vista, o arrasto e as ligações
/// são os da bancada, sobre a planta ([TemplateScale]). O id da bancada é o do
/// template aberto.
class TemplateCanvasRepository implements CanvasRepository {
  TemplateCanvasRepository(this._templates, this._bench);

  final TemplateRepository _templates;

  /// O canvas das bancadas, dono do aviso de foco ao core.
  final CanvasRepository _bench;

  /// Os nós como o core os tem: o lugar de verdade de cada card.
  var _nodes = const <TemplateNode>[];

  Future<void> _run(Future<void> Function() act) async {
    try {
      await act();
    } on TemplateRefused catch (refused) {
      throw CanvasRefused(refused.message);
    } on TemplateOffline {
      throw const CanvasOffline();
    }
  }

  @override
  Stream<CanvasSnapshot> watch(String workbenchId) =>
      _templates.watch(workbenchId).map((board) {
        _nodes = board.nodes;
        return CanvasSnapshot(
          links: board.links,
          cards: [
            for (final n in board.nodes)
              CanvasCard(
                id: n.id,
                kind: n.kind,
                title: n.id,
                frame: TemplateScale.shown(n.kind, n.frame),
                port: n.port,
                linkable: n.linkable,
              ),
          ],
        );
      });

  @override
  Future<void> saveFrames(String workbenchId, Map<String, Rect> frames) async {
    final moved = <String, Rect>{};
    for (final n in _nodes) {
      final corner = frames[n.id]?.topLeft;
      final shown = TemplateScale.shown(n.kind, n.frame);
      if (corner == null || corner == shown.topLeft) continue;
      moved[n.id] = TemplateScale.moved(n.frame, shown, corner);
    }
    if (moved.isEmpty) return;
    await _run(() => _templates.place(workbenchId, moved));
  }

  @override
  Future<void> placeNode(
    String workbenchId,
    CanvasTool tool,
    Rect frame, {
    String? component,
  }) => _run(
    () => _templates.add(
      workbenchId,
      TemplateScale.placed(frame.topLeft),
      component: component,
    ),
  );

  // Um template não se solta dentro de outro.
  @override
  Future<List<String>> addTemplate(
    String workbenchId,
    String template,
    Offset at,
  ) async => const [];

  @override
  Future<void> createLink(String workbenchId, String from, String to) =>
      _run(() => _templates.link(workbenchId, from, to));

  @override
  Future<void> removeLink(String workbenchId, EdgeLink link) =>
      _run(() => _templates.unlink(workbenchId, link));

  @override
  Future<void> cycleLink(String workbenchId, EdgeLink link) =>
      _run(() => _templates.turn(workbenchId, link));

  @override
  Future<void> setLinkLimit(String workbenchId, EdgeLink link, int? maxSends) =>
      _run(() => _templates.limit(workbenchId, link, maxSends));

  @override
  Future<void> removeNode(String workbenchId, String nodeId) =>
      _run(() => _templates.remove(workbenchId, nodeId));

  // Nada aqui tem pasta nem processo.
  @override
  Future<void> openFolder(String workbenchId, String nodeId) async {}

  @override
  Future<void> openInEditor(String workbenchId, {String? nodeId}) async {}

  @override
  Future<void> setFocus({
    required bool appActive,
    String? workbenchId,
    String? nodeId,
    Size? window,
  }) =>
      // Só o app: nenhum terminal está à vista, e o core precisa esquecer o
      // que tinha o foco, senão daria por visto o aviso dele.
      _bench.setFocus(appActive: appActive);
}
