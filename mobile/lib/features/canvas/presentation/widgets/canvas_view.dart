import 'dart:async';
import 'dart:math' as math;

import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/library/domain/repository/library_repository.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/navigation.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../core/adapters/injector.dart';
import '../../../agent/presentation/page/agent_page.dart';
import '../../../library/domain/bench_place.dart';
import '../../../library/presentation/page/library_page.dart';
import '../../../terminal/presentation/page/terminal_page.dart';
import 'canvas_node.dart';
import 'edges_painter.dart';

/// O canvas da bancada, com os cards onde estão no computador. Aqui se olha, se
/// traz gente e se liga; arrumar o lugar de cada um é de lá.
class CanvasView extends StatelessWidget {
  const CanvasView({
    required this.benchId,
    required this.agents,
    required this.says,
    required this.onQueue,
    super.key,
  });

  final String benchId;
  final Map<String, ChatParticipantInfo> agents;

  /// A última coisa que um agente disse ou faz.
  final String Function(String agent) says;
  final VoidCallback onQueue;

  @override
  Widget build(BuildContext context) => Feed<CanvasSnapshot>(
    open: () => inject<CanvasRepository>().watch(benchId),
    builder: (context, snapshot) => snapshot == null
        ? const Center(child: Spinner(size: 24))
        : _Canvas(this, snapshot),
  );
}

class _Canvas extends StatefulWidget {
  const _Canvas(this.view, this.snapshot);

  final CanvasView view;
  final CanvasSnapshot snapshot;

  @override
  State<_Canvas> createState() => _CanvasState();
}

class _CanvasState extends State<_Canvas> with SingleTickerProviderStateMixin {
  static const _least = 0.1;
  static const _most = 1.5;

  late final _flow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  /// Nulo é "tudo à vista".
  double? _zoom;
  var _pan = Offset.zero;
  var _zoomBefore = 1.0;

  /// Ligando dois: vazio espera quem manda, depois quem recebe.
  String? _linking;

  List<CanvasCard> get _cards => widget.snapshot.cards;
  String get _bench => widget.view.benchId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _flow.stop();
    } else {
      unawaited(_flow.repeat());
    }
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  /// O zoom e o deslocamento com tudo à vista.
  (double, Offset) _fit(Size box) {
    if (_cards.isEmpty) return (0.5, Offset.zero);
    final all = _cards
        .map((card) => card.frame)
        .reduce((a, b) => a.expandToInclude(b));
    final zoom = math
        .min((box.width - 20) / all.width, (box.height - 40) / all.height)
        .clamp(_least, 1.0);
    final pan = box.center(Offset.zero) - all.center * zoom;
    // Sobrando altura, encosta em cima: a leitura começa por ali.
    return (zoom, Offset(pan.dx, math.min(pan.dy, 28 - all.top * zoom)));
  }

  void _zoomTo(double zoom, Offset focal, Size box) {
    final (before, pan) = _view(box);
    final next = zoom.clamp(_least, _most);
    setState(() {
      _pan = focal - (focal - pan) * (next / before);
      _zoom = next;
    });
  }

  (double, Offset) _view(Size box) => switch (_zoom) {
    null => _fit(box),
    final zoom => (zoom, _pan),
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return ColoredBox(
      color: c.graphite,
      child: LayoutBuilder(
        builder: (context, whole) {
          final box = Size(
            whole.maxWidth,
            whole.maxHeight - 54 - footerInset(context),
          );
          final (zoom, pan) = _view(box);
          return Column(
            children: [
              SizedBox.fromSize(size: box, child: _board(c, box, zoom, pan)),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12, 0, 12, footerInset(context)),
                  child: _bar(c, box, zoom),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _board(EgeonColors c, Size box, double zoom, Offset pan) {
    Rect place(Rect frame) =>
        (frame.topLeft * zoom + pan) & (frame.size * zoom);
    final frames = {for (final card in _cards) card.id: place(card.frame)};
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onScaleStart: (_) => _zoomBefore = zoom,
      onScaleUpdate: (d) {
        final next = (_zoomBefore * d.scale).clamp(_least, _most);
        final focal = d.localFocalPoint;
        setState(() {
          _pan = focal - (focal - d.focalPointDelta - pan) * (next / zoom);
          _zoom = next;
        });
      },
      child: Stage(
        glow: c.idSlate,
        at: const Offset(0.5, 0.45),
        strength: 0.12,
        child: ClipRect(
          child: Stack(
            children: [
              if (_cards.isEmpty)
                const Center(
                  child: EmptyNote(
                    title: 'O canvas está vazio',
                    text: 'Traga um componente pelo primeiro botão.',
                    child: Cast(),
                  ),
                ),
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: EdgesPainter(
                      links: widget.snapshot.links,
                      frames: frames,
                      rail: c.lineStrong,
                      flow: c.accent,
                      progress: _flow,
                    ),
                  ),
                ),
              ),
              for (final card in _cards)
                Positioned.fromRect(
                  rect: frames[card.id]!,
                  child: CanvasNode(
                    key: ValueKey('card-${card.id}'),
                    card: card,
                    persona: _persona(card),
                    says: card.kind == NodeKind.agent
                        ? widget.view.says(card.id)
                        : card.description.isNotEmpty
                        ? card.description
                        : card.subtitle,
                    picked: _linking == card.id,
                    onPressed: () => _tap(card),
                    onLongPress: () => unawaited(_more(card)),
                  ),
                ),
              if (_linking case final from?)
                Positioned(
                  left: 12,
                  right: 12,
                  top: 12,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: c.steel,
                        borderRadius: BorderRadius.circular(EgeonRadius.full),
                      ),
                      child: Text(
                        from.isEmpty
                            ? 'Toque em quem vai chamar'
                            : 'Agora em quem ele pode chamar',
                        style: TouchType.label,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Persona _persona(CanvasCard card) =>
      Persona(card.id, avatar: card.avatar, color: card.color);

  void _tap(CanvasCard card) {
    switch (_linking) {
      case null:
        _open(card);
      case '':
        setState(() => _linking = card.id);
      case final from:
        setState(() => _linking = null);
        if (from == card.id) return;
        unawaited(
          attempt(
            context,
            () => inject<CanvasRepository>().createLink(_bench, from, card.id),
          ),
        );
    }
  }

  void _open(CanvasCard card) {
    switch (card.kind) {
      case NodeKind.agent when widget.view.agents.containsKey(card.id):
        unawaited(push(context, AgentPage(benchId: _bench, agentId: card.id)));
      case NodeKind.agent || NodeKind.shell:
        if (card.screen case final screen?) {
          unawaited(
            push(
              context,
              TerminalPage(
                benchId: _bench,
                screen: screen,
                who: card.kind == NodeKind.agent ? _persona(card) : null,
                title: card.title,
              ),
            ),
          );
        }
      case NodeKind.queue:
        widget.view.onQueue();
      case NodeKind.web:
        unawaited(_more(card));
    }
  }

  Future<void> _more(CanvasCard card) {
    final canvas = inject<CanvasRepository>();
    void go(Future<void> Function() what) => unawaited(attempt(context, what));
    String title(String id) =>
        _cards.where((other) => other.id == id).firstOrNull?.title ?? id;
    return showActions(
      context,
      title: card.kind == NodeKind.web ? card.subtitle : card.title,
      actions: [
        for (final link in widget.snapshot.links)
          if (link.a == card.id || link.b == card.id) ...[
            (
              icon: EgIcons.connect,
              label: 'Virar ${_arrow(link, title)}',
              run: () => go(() => canvas.cycleLink(_bench, link)),
              danger: false,
            ),
            (
              icon: EgIcons.link,
              label:
                  'Desligar de '
                  '${title(link.a == card.id ? link.b : link.a)}',
              run: () => go(() => canvas.removeLink(_bench, link)),
              danger: false,
            ),
          ],
        (
          icon: EgIcons.x,
          label: 'Tirar da bancada…',
          run: () => unawaited(_remove(card)),
          danger: true,
        ),
      ],
    );
  }

  /// Quem chama quem, como está agora.
  static String _arrow(EdgeLink link, String Function(String) title) {
    final arrow = link.isBidirectional
        ? '↔'
        : link.aToB
        ? '→'
        : '←';
    return '${title(link.a)} $arrow ${title(link.b)}';
  }

  Future<void> _remove(CanvasCard card) async {
    final sure = await confirm(
      context,
      title: 'Tirar ${card.title} da bancada?',
      text: 'O terminal dele fecha no computador.',
      action: 'Tirar',
    );
    if (!sure || !mounted) return;
    await attempt(
      context,
      () => inject<CanvasRepository>().removeNode(_bench, card.id),
    );
  }

  Future<void> _bring() async {
    List<ComponentInfo>? all;
    await attempt(context, () async {
      all = (await inject<LibraryRepository>().watch().first).components;
    });
    final components = all;
    if (components == null || !mounted) return;
    final picked = await showSheet<ComponentInfo>(
      context,
      (context) => _Components(components),
    );
    if (picked == null || !mounted) return;
    await _place(CanvasTool.agent, component: picked.name);
  }

  Future<void> _place(CanvasTool tool, {String? component}) async {
    final done = await attempt(
      context,
      () => inject<CanvasRepository>().placeNode(
        _bench,
        tool,
        freeCorner(_cards) & tool.defaultNodeSize,
        component: component,
      ),
    );
    if (done && mounted) setState(() => _zoom = null);
  }

  Widget _bar(EgeonColors c, Size box, double zoom) {
    final center = box.center(Offset.zero);
    Widget rule() => Container(width: 1, height: 24, color: c.line);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.window),
        border: Border.all(color: c.line),
      ),
      child: LayoutBuilder(
        builder: (context, bar) => FittedBox(
          fit: BoxFit.scaleDown,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: bar.maxWidth),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TouchIcon(
                  EgIcons.agent,
                  key: const ValueKey('bring-component'),
                  label: 'Trazer um componente',
                  color: c.textPrimary,
                  onPressed: _bring,
                ),
                TouchIcon(
                  EgIcons.terminal,
                  label: 'Abrir um terminal comum',
                  onPressed: () => unawaited(_place(CanvasTool.shell)),
                ),
                TouchIcon(
                  EgIcons.connect,
                  key: const ValueKey('link-agents'),
                  label: 'Ligar dois agentes',
                  selected: _linking != null,
                  onPressed: _cards.length < 2
                      ? null
                      : () => setState(
                          () => _linking = _linking == null ? '' : null,
                        ),
                ),
                rule(),
                TouchIcon(
                  EgIcons.minus,
                  label: 'Afastar',
                  onPressed: () => _zoomTo(zoom / 1.25, center, box),
                ),
                Text(
                  '${(zoom * 100).round()}%',
                  style: TouchType.mono(12).copyWith(color: c.textPrimary),
                ),
                TouchIcon(
                  EgIcons.plus,
                  label: 'Aproximar',
                  onPressed: () => _zoomTo(zoom * 1.25, center, box),
                ),
                rule(),
                TouchIcon(
                  EgIcons.fit,
                  label: 'Ver tudo',
                  onPressed: () => setState(() => _zoom = null),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Os componentes da biblioteca, para trazer um à bancada.
class _Components extends StatelessWidget {
  const _Components(this.all);

  final List<ComponentInfo> all;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Trazer um componente', style: TouchType.sheet),
        const SizedBox(height: 8),
        if (all.isEmpty) const EmptyNote(title: 'A biblioteca está vazia'),
        for (final item in all)
          Pressable(
            key: ValueKey('bring-${item.name}'),
            semanticLabel: item.name,
            onPressed: () => Navigator.of(context).pop(item),
            builder: (context, s) => ListRow(
              leading: RoundFace(componentPersona(item), size: 44),
              name: named(item.name, componentPersona(item).tint(c)),
              detail: item.template.description ?? item.subtitle,
            ),
          ),
      ],
    );
  }
}
