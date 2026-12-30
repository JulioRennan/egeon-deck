import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/layer.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/component_drag.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import '../../../canvas/presentation/cubit/canvas_commands.dart';
import '../../../canvas/presentation/cubit/canvas_cubit.dart';
import '../../../canvas/presentation/widgets/canvas_gestures.dart';
import '../../../canvas/presentation/widgets/canvas_grid.dart';
import '../../../canvas/presentation/widgets/canvas_world.dart';
import '../../../canvas/presentation/widgets/component_drop_area.dart';
import '../../../canvas/presentation/widgets/edge_controls.dart';
import '../../../canvas/presentation/widgets/edge_limit_dialog.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../domain/entities/template_board.dart';
import '../cubit/template_cubit.dart';
import 'template_bar.dart';
import 'template_card_view.dart';
import 'template_guides.dart';
import 'template_shell_popover.dart';

/// O canvas do template com a faixa de cima e a barra de baixo. O arrasto, as
/// ligações e o zoom são os do canvas da bancada; aqui muda o card e o que se
/// põe nele.
class TemplateSurface extends StatefulWidget {
  const TemplateSurface(this.state, {this.commands, super.key});

  final TemplateOnScreen state;
  final CanvasCommands? commands;

  @override
  State<TemplateSurface> createState() => _TemplateSurfaceState();
}

class _TemplateSurfaceState extends State<TemplateSurface> {
  late final CanvasCubit _canvas = context.read<CanvasCubit>();
  TemplateCubit get _template => context.read<TemplateCubit>();

  /// O terminal com os campos abertos.
  String? _open;
  Layer? _fields;

  /// O terminal que a barra acabou de criar: os campos dele se abrem quando o
  /// card chega do core.
  String? _fresh;

  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    widget.commands?.attach(_canvas);
    // Como o canvas da bancada, que saiu da tela e não avisa mais: o core
    // decide por aqui o que vira notificação.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null) {
      _canvas.setAppActive(lifecycle == AppLifecycleState.resumed);
    }
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) =>
          _canvas.setAppActive(state == AppLifecycleState.resumed),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    widget.commands?.detach(_canvas);
    final fields = _fields;
    if (fields != null) {
      // Fechar mexe no Overlay, que não se refaz no meio da desmontagem.
      WidgetsBinding.instance.addPostFrameCallback((_) => fields.close());
    }
    super.dispose();
  }

  RenderBox get _box => context.findRenderObject()! as RenderBox;

  Offset _local(Offset global) => _box.globalToLocal(global);

  Future<void> _addShell() async {
    final spot = TemplateScale.free(
      _canvas.visibleDocument.center -
          TemplateScale.card(NodeKind.shell).center(Offset.zero),
      TemplateScale.card(NodeKind.shell),
      _canvas.state.frames.values,
    );
    final id = await _template.add(spot);
    if (id == null || !mounted) return;
    setState(() => _fresh = id);
  }

  void _openFresh() {
    final id = _fresh;
    if (id == null || !_canvas.state.frames.containsKey(id)) return;
    final node = widget.state.board.nodes.where((n) => n.id == id).firstOrNull;
    if (node == null) return;
    _fresh = null;
    _openFields(node);
  }

  void _openFields(TemplateNode node) {
    final frame = _canvas.state.frames[node.id];
    if (frame == null || (_fields?.isOpen ?? false)) return;
    final view = _canvas.state.viewport;
    final template = _template;
    setState(() => _open = node.id);
    _fields = showTemplateShell(
      context,
      node: node,
      anchor: Rect.fromPoints(
        _box.localToGlobal(view.toScreen(frame.topLeft)),
        _box.localToGlobal(view.toScreen(frame.bottomRight)),
      ),
      onDone: (fields) => unawaited(
        template.setShell(
          node.id,
          name: fields.name,
          command: fields.command,
          folder: fields.folder,
        ),
      ),
      onClosed: () {
        _fields = null;
        if (mounted) setState(() => _open = null);
      },
    );
  }

  Future<void> _limit(EdgeLink link) async {
    final asked = await askEdgeLimit(context, link);
    if (asked != null) await _canvas.setLimit(link, asked.limit);
  }

  void _drop(ComponentDrag component, Offset corner) => unawaited(
    _template.add(
      _canvas.state.viewport.toDocument(corner),
      component: component.name,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final editing = widget.state is TemplateEditing;
    if (_fresh != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openFresh();
      });
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.biggest;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _canvas.resize(size);
        });
        final canvas = BlocBuilder<CanvasCubit, CanvasState>(
          builder: (context, state) => _surface(state, editing: editing),
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            if (editing)
              ComponentDropArea(
                sizeOnScreen: (component) =>
                    TemplateScale.card(component.kind) *
                    _canvas.state.viewport.zoom,
                onDrop: _drop,
                child: canvas,
              )
            else
              canvas,
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: TemplateBar(widget.state),
            ),
            if (editing) ...[
              Positioned(
                top: TemplateBar.height + 14,
                left: EgeonSpace.s5,
                right: EgeonSpace.s5,
                child: TemplateHint(saved: widget.state.board.origin != null),
              ),
              if (widget.state.board.nodes.isEmpty)
                const Positioned.fill(child: TemplateEmpty()),
              Positioned(
                left: 0,
                right: 0,
                bottom: EgeonSpace.s5,
                child: Center(
                  child: TemplateTools(
                    onShell: () => unawaited(_addShell()),
                    active: _open != null,
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _surface(CanvasState state, {required bool editing}) {
    final hovered = switch (state) {
      CanvasLinkHovered(:final link) when editing => link,
      _ => null,
    };
    final pending = switch (state) {
      CanvasLinking(:final pending) => pending,
      _ => null,
    };
    final target = pending == null ? null : _target(state, pending);
    final nodes = {for (final n in widget.state.board.nodes) n.id: n};
    return CanvasGestures(
      hovering: editing,
      builder: (context, background) => Stack(
        children: [
          Positioned.fill(child: CanvasGrid(viewport: state.viewport)),
          Positioned.fill(child: background),
          Positioned.fill(
            child: CanvasWorld(
              state: state,
              hovered: hovered,
              cards: [
                for (final card in state.cards)
                  if (nodes[card.id] case final node?)
                    _card(
                      node,
                      card.frame,
                      editing: editing,
                      hot: target == node.id || _open == node.id,
                      linking: target == node.id || pending?.from == node.id,
                    ),
              ],
            ),
          ),
          Positioned.fill(
            child: EdgeLabelsLayer(
              links: state.links,
              frames: state.frames,
              viewport: state.viewport,
              hidden: hovered,
            ),
          ),
          if (hovered != null)
            Positioned.fill(
              child: EdgeControlsLayer(
                link: hovered,
                frames: state.frames,
                viewport: state.viewport,
                onCycle: () => _canvas.cycleDirection(hovered),
                onLimit: () => unawaited(_limit(hovered)),
                onRemove: () => _canvas.removeLink(hovered),
              ),
            ),
          if (pending != null && target != null)
            LinkDropTag(
              from: pending.from,
              to: target,
              at: state.viewport.toScreen(pending.to),
            ),
        ],
      ),
    );
  }

  /// O card que recebe a ligação no ar, se soltar agora.
  static String? _target(CanvasState state, PendingLink pending) {
    CanvasCard? from;
    CanvasCard? over;
    for (final card in state.cards) {
      if (card.id == pending.from) {
        from = card;
      } else if (over == null && card.frame.contains(pending.to)) {
        over = card;
      }
    }
    if (from == null || over == null) return null;
    return from.linkable.contains(over.id) ? over.id : null;
  }

  Widget _card(
    TemplateNode node,
    Rect frame, {
    required bool editing,
    required bool hot,
    required bool linking,
  }) => Positioned.fromRect(
    key: ValueKey('template-card-${node.id}'),
    rect: frame.inflate(TemplateCardView.margin),
    child: RepaintBoundary(
      child: TemplateCardView(
        node,
        hot: hot,
        linking: linking,
        gestures: !editing
            ? null
            : TemplateCardGestures(
                onGrab: (p) => _canvas.beginCardDrag(node.id, _local(p)),
                onDrag: (p) => _canvas.dragCard(_local(p)),
                onDrop: _canvas.endCardGesture,
                onRemove: () => unawaited(_canvas.removeCard(node.id)),
                onPortDrag: (p) => _canvas.portDrag(node.id, _local(p)),
                onPortRelease: (p) =>
                    unawaited(_canvas.portRelease(node.id, _local(p))),
                onPortCancel: _canvas.portCancel,
                onPressed: node.kind == NodeKind.shell
                    ? () => _openFields(node)
                    : null,
              ),
      ),
    ),
  );
}
