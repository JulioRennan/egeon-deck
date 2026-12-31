import 'dart:async';
import 'dart:math' as math;

import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:egeon_client/core/domain/entities/organization.dart';
import 'package:egeon_client/core/domain/entities/workbench_node.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_tool.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import 'package:egeon_client/features/canvas/domain/repository/canvas_repository.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/node/agent/domain/entities/node_form_view.dart';
import 'package:egeon_ds/commons/widgets/eg/dashed_border.dart';
import 'package:egeon_ds/commons/widgets/eg/motion_clock.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_flow.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_traffic.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/services.dart';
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
import '../../../terminal/presentation/page/terminal_page.dart';
import 'canvas_node.dart';
import 'edges_painter.dart';
import 'team_sheet.dart';

/// O canvas da bancada, com os cards onde estão no computador. O dedo anda pelo
/// canvas; segurar um card o levanta, para mudar de lugar.
class CanvasView extends StatelessWidget {
  const CanvasView({
    required this.benchId,
    required this.agents,
    required this.says,
    required this.onQueue,
    this.bench,
    super.key,
  });

  final String benchId;
  final OrgBench? bench;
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

class _CanvasState extends State<_Canvas> implements ComponentCarrier {
  static const _least = 0.1;
  static const _most = 1.5;

  /// Nulo é "tudo à vista".
  double? _zoom;
  var _pan = Offset.zero;
  var _zoomBefore = 1.0;

  /// Ligando dois: vazio espera quem manda, depois quem recebe.
  String? _linking;

  /// O card no dedo, de onde ele saiu e se já andou.
  ({String id, Rect from, bool moved})? _lifted;

  /// Os lugares que o computador ainda não confirmou.
  final _placed = <String, Rect>{};
  var _saving = false;

  /// Antes disto o dedo só tremeu, e soltar abre o menu.
  static const _slop = 8.0;

  List<CanvasCard> get _cards => [
    for (final card in widget.snapshot.cards)
      if (_placed[card.id] case final frame?)
        card.copyWith(frame: frame)
      else
        card,
  ];
  String get _bench => widget.view.benchId;

  /// O card no dedo muda de pilha sem perder o gesto.
  final _cardKeys = <String, GlobalKey>{};
  final _boardKey = GlobalKey();
  final _barKey = GlobalKey();

  /// O card no dedo está sobre "Solte para tirar".
  var _overBin = false;

  /// O dedo está na metade esquerda: o texto vai para a outra, à vista.
  var _onLeft = true;

  @override
  final carrying = ValueNotifier(false);

  /// O componente que vem da biblioteca, no dedo, e onde ele está no canvas.
  ({ComponentInfo item, Offset at})? _coming;

  @override
  void didUpdateWidget(_Canvas old) {
    super.didUpdateWidget(old);
    if (_lifted == null && !_saving) _placed.clear();
  }

  @override
  void dispose() {
    carrying.dispose();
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

  void _lift(CanvasCard card, double zoom, Offset pan) {
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _lifted = (id: card.id, from: card.frame, moved: false);
      // Com tudo à vista o enquadramento seguiria o card.
      _zoom = zoom;
      _pan = pan;
    });
  }

  void _drag(Offset by, Offset finger, double zoom) {
    final lifted = _lifted;
    if (lifted == null || (!lifted.moved && by.distance < _slop)) return;
    final bar = _barKey.currentContext?.findRenderObject();
    final overBin =
        bar is RenderBox && bar.globalToLocal(finger).dy >= 0 && lifted.moved;
    if (overBin && !_overBin) unawaited(HapticFeedback.selectionClick());
    final to = lifted.from.topLeft + by / zoom;
    setState(() {
      _overBin = overBin;
      _onLeft = finger.dx < MediaQuery.sizeOf(context).width / 2;
      _lifted = (id: lifted.id, from: lifted.from, moved: true);
      _placed[lifted.id] =
          Offset(to.dx.roundToDouble(), to.dy.roundToDouble()) &
          lifted.from.size;
    });
  }

  void _putBack() => setState(() {
    if (_lifted case final lifted?) _placed.remove(lifted.id);
    _lifted = null;
    _overBin = false;
  });

  Future<void> _drop(CanvasCard card, double zoom) async {
    if (_overBin) {
      _putBack();
      return _remove(card);
    }
    final moved = _lifted?.moved ?? false;
    setState(() => _lifted = null);
    if (!moved) return _more(card);
    _makeRoom(_cards.map((card) => card.frame), zoom);
    await _save();
  }

  /// O canvas do computador começa no zero: em vez de barrar o que passa da
  /// borda, anda todo mundo, e a vista junto. Devolve quanto andou.
  Offset _makeRoom(Iterable<Rect> frames, double zoom) {
    final all = frames.reduce((a, b) => a.expandToInclude(b));
    final shift = Offset(math.max(0, -all.left), math.max(0, -all.top));
    if (shift == Offset.zero) return shift;
    setState(() {
      for (final card in _cards) {
        _placed[card.id] = card.frame.shift(shift);
      }
      _pan -= shift * zoom;
    });
    return shift;
  }

  Future<bool> _save() async {
    final frames = Map.of(_placed);
    if (frames.isEmpty) return true;
    setState(() => _saving = true);
    final done = await attempt(
      context,
      () => inject<CanvasRepository>().saveFrames(_bench, frames),
    );
    if (!mounted) return false;
    setState(() {
      _saving = false;
      if (_lifted != null) return;
      // Dando certo, o lugar novo vale até o computador contar o dele.
      if (!done) _placed.clear();
    });
    return done;
  }

  Offset? _onBoard(Offset finger) {
    final board = _boardKey.currentContext?.findRenderObject();
    if (board is! RenderBox) return null;
    final at = board.globalToLocal(finger);
    return board.size.contains(at) ? at : null;
  }

  Rect _landing(Offset at, double zoom, Offset pan) {
    final size = CanvasTool.agent.defaultNodeSize;
    final center = (at - pan) / zoom;
    final corner = center - size.center(Offset.zero);
    return Offset(corner.dx.roundToDouble(), corner.dy.roundToDouble()) & size;
  }

  @override
  void carry(ComponentInfo item, Offset at) {
    carrying.value = true;
    final board = _onBoard(at);
    setState(() => _coming = board == null ? null : (item: item, at: board));
  }

  @override
  bool drop(ComponentInfo item, Offset at) {
    final board = _onBoard(at);
    if (board == null) {
      cancel();
      return false;
    }
    setState(() => _coming = null);
    unawaited(_land(item, board));
    return true;
  }

  @override
  void cancel() {
    if (!mounted || !carrying.value) return;
    carrying.value = false;
    setState(() => _coming = null);
  }

  Future<void> _land(ComponentInfo item, Offset at) async {
    final (zoom, pan) = _view(_boardKey.currentContext!.size!);
    // Sem isto o canvas se reenquadraria e o card cairia longe do dedo.
    setState(() {
      _zoom = zoom;
      _pan = pan;
    });
    final frame = _landing(at, zoom, pan);
    final shift = _makeRoom([
      frame,
      for (final card in _cards) card.frame,
    ], zoom);
    if (shift != Offset.zero && !await _save()) return;
    if (!mounted) return;
    await attempt(
      context,
      () => inject<CanvasRepository>().placeNode(
        _bench,
        CanvasTool.agent,
        frame.shift(shift),
        component: item.name,
      ),
    );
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
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                key: _barKey,
                left: 12,
                right: 12,
                top: box.height,
                bottom: footerInset(context),
                child: (_lifted?.moved ?? false) ? _bin(c) : _bar(c, box, zoom),
              ),
              // Por cima da barra: o card no dedo passa sobre ela.
              Positioned.fromRect(
                key: _boardKey,
                rect: Offset.zero & box,
                child: _board(c, box, zoom, pan),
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
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: ClipRect(
                child: Stack(
                  children: [
                    if (_cards.isEmpty && _coming == null)
                      const Center(
                        child: EmptyNote(
                          title: 'O canvas está vazio',
                          text: 'Toque no + para trazer um componente.',
                          child: Cast(),
                        ),
                      ),
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: EdgesPainter(
                            links: widget.snapshot.links,
                            traffic: EdgeTraffic.of(
                              widget.snapshot.links,
                              _cards,
                            ),
                            frames: frames,
                            rail: c.lineStrong,
                            flow: c.running,
                            progress: MediaQuery.disableAnimationsOf(context)
                                ? kAlwaysDismissedAnimation
                                : MotionClock.cycle(EdgeFlow.period),
                          ),
                        ),
                      ),
                    ),
                    for (final card in _cards)
                      if (card.id != _lifted?.id)
                        _node(card, frames[card.id]!, zoom, pan),
                    if (_coming case final coming?)
                      Positioned.fromRect(
                        key: const ValueKey('landing'),
                        rect: place(_landing(coming.at, zoom, pan)),
                        child: DashedBorder(
                          color: c.accent,
                          radius: EgeonRadius.xl,
                          width: 2,
                          dash: const (6, 4),
                          child: ColoredBox(color: c.accentSoft),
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
                              borderRadius: BorderRadius.circular(
                                EgeonRadius.full,
                              ),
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
            // O que está no dedo passa por cima de tudo, até da barra.
            for (final card in _cards)
              if (card.id == _lifted?.id)
                _node(card, frames[card.id]!, zoom, pan),
            if (_coming case final coming?)
              Positioned(
                left: coming.at.dx - ComponentFigure.width / 2,
                top: coming.at.dy - 130,
                child: IgnorePointer(
                  child: Transform.rotate(
                    angle: -0.05,
                    child: ComponentFigure(coming.item, plus: false),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _node(CanvasCard card, Rect at, double zoom, Offset pan) =>
      Positioned.fromRect(
        key: ValueKey('card-${card.id}'),
        rect: at,
        child: CanvasNode(
          key: _cardKeys.putIfAbsent(card.id, GlobalKey.new),
          card: card,
          persona: _persona(card),
          says: card.kind == NodeKind.agent
              ? widget.view.says(card.id)
              : card.description.isNotEmpty
              ? card.description
              : card.subtitle,
          picked: _linking == card.id,
          onPressed: () => _tap(card),
          lifted: _lifted?.id == card.id,
          onLift: () => _lift(card, zoom, pan),
          onDrag: (by, finger) => _drag(by, finger, zoom),
          onDrop: () => unawaited(_drop(card, zoom)),
          onDragCancel: _putBack,
        ),
      );

  /// O lugar da barra enquanto um card está no dedo.
  Widget _bin(EgeonColors c) => DashedBorder(
    key: const ValueKey('bin'),
    color: c.danger,
    radius: EgeonRadius.window,
    width: 1.5,
    child: Container(
      decoration: BoxDecoration(
        color: c.danger.withValues(alpha: _overBin ? 0.32 : 0.16),
        borderRadius: BorderRadius.circular(EgeonRadius.window),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 26),
      child: Row(
        mainAxisAlignment: _onLeft
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          EgIcon(EgIcons.trash, size: EgIconSize.lg, color: c.danger),
          const SizedBox(width: 10),
          Text(
            'Solte para tirar',
            style: TouchType.button.copyWith(color: c.danger),
          ),
        ],
      ),
    ),
  );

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
      case NodeKind.queue when promptQueues:
        widget.view.onQueue();
      case NodeKind.web || NodeKind.queue:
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
      title:
          'Tirar ${card.kind == NodeKind.web ? card.subtitle : card.title} '
          'da bancada?',
      text: leavingWords(card) ?? 'Ele sai do canvas do computador também.',
      action: 'Tirar',
    );
    if (!sure || !mounted) return;
    await attempt(
      context,
      () => inject<CanvasRepository>().removeNode(_bench, card.id),
    );
  }

  Future<void> _team() async {
    carrying.value = false;
    await showTeam(
      context,
      benchId: _bench,
      bench: widget.view.bench,
      onBrought: () {
        if (mounted) setState(() => _zoom = null);
      },
      carrier: this,
    );
  }

  Future<void> _place(CanvasTool tool) async {
    final done = await attempt(
      context,
      () => inject<CanvasRepository>().placeNode(
        _bench,
        tool,
        freeCorner(_cards) & tool.defaultNodeSize,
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
                Pressable(
                  key: const ValueKey('team'),
                  semanticLabel: 'Montar o time',
                  onPressed: _team,
                  builder: (context, s) => Container(
                    width: touchTarget,
                    height: touchTarget,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.pressed ? c.primaryPressed : c.primary,
                      borderRadius: BorderRadius.circular(EgeonRadius.lg),
                    ),
                    child: EgIcon(
                      EgIcons.plus,
                      size: EgIconSize.lg,
                      color: c.onPrimary,
                    ),
                  ),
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
                  style: TouchType.mono(13).copyWith(color: c.textPrimary),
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
