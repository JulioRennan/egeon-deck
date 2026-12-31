import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/attention_ring.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/motion_clock.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/permission_request.dart';
import '../cubit/chat_conversation_cubit.dart';
import 'chat_people.dart';
import 'chat_palette.dart';
import 'chat_rooms.dart';
import 'chat_talk.dart';
import 'node_conversation.dart';
import 'permission_trays.dart';

/// O retrato de um agente, que é de outra feature.
typedef AgentFaceBuilder = Widget Function(String nodeId, double size);

/// O que o composer do mini chat tem de outras features, para ser o mesmo do
/// chat da bancada: o "modelo · esforço · contexto" e a conversa por voz.
class MiniChatParts {
  const MiniChatParts({
    required this.traitsFor,
    required this.talkStarter,
    this.talk,
  });

  final Widget Function(String nodeId) traitsFor;
  final Widget Function(
    String nodeId,
    Widget Function(VoidCallback? start) builder,
  )
  talkStarter;

  /// A conversa por voz aberta com um agente desta bancada.
  final ChatTalk? talk;
}

/// [child] com o mini chat e os pedidos de permissão dos agentes por cima
/// (decisão 123). As cabecinhas são o [AgentsStrip], que o [child] põe onde
/// quiser.
class BenchAgents extends StatelessWidget {
  const BenchAgents({
    required this.workbenchId,
    required this.face,
    required this.child,
    this.parts,
    this.quiet = false,
    super.key,
  });

  final String workbenchId;
  final AgentFaceBuilder face;
  final MiniChatParts? parts;
  final Widget child;

  /// O chat da bancada está à vista e já mostra os pedidos: aqui não repete.
  final bool quiet;

  /// Abre o mini chat com [node], de dentro do `child`.
  static void open(BuildContext context, String node) =>
      context.findAncestorStateOfType<_BenchAgentsState>()?._show(node);

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey('bench-agents-$workbenchId'),
    create: (_) => inject<ChatConversationCubit>(workbenchId),
    child: _BenchAgents(
      workbenchId: workbenchId,
      face: face,
      quiet: quiet,
      parts: parts,
      child: child,
    ),
  );
}

class _BenchAgents extends StatefulWidget {
  const _BenchAgents({
    required this.workbenchId,
    required this.face,
    required this.quiet,
    required this.parts,
    required this.child,
  });

  final String workbenchId;
  final AgentFaceBuilder face;
  final bool quiet;
  final MiniChatParts? parts;
  final Widget child;

  @override
  State<_BenchAgents> createState() => _BenchAgentsState();
}

class _BenchAgentsState extends State<_BenchAgents> {
  /// O agente do mini chat aberto.
  final _open = ValueNotifier<String?>(null);

  /// As cabecinhas em grade; vive aqui para sobreviver à troca de lateral.
  final _grid = ValueNotifier(false);

  void _toggle(ChatParticipantInfo agent) {
    context.read<ChatConversationCubit>().seen();
    _open.value = _open.value == agent.id ? null : agent.id;
  }

  void _show(String node) => _open.value = node;

  void _close() => _open.value = null;

  @override
  void initState() {
    super.initState();
    _open.addListener(_opened);
  }

  void _opened() => setState(() {});

  @override
  void dispose() {
    _open.dispose();
    _grid.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<ChatConversationCubit>().state;
    final all = [
      for (final p in state.participants)
        if (p.isAgent) p,
    ];
    final open = all.where((p) => p.id == _open.value).firstOrNull;
    // Um pedido por vez, do mais antigo; o do mini chat aberto vem dentro dele.
    final asking = widget.quiet
        ? null
        : state.permissions
              .where((p) => open == null || !_asks(p, open))
              .firstOrNull;
    return LayoutBuilder(
      builder: (context, box) => Stack(
        children: [
          Positioned.fill(child: widget.child),
          if (open != null || asking != null)
            Positioned(
              // Ao lado da lateral, para trocar de agente com a conversa aberta;
              // sem largura para isso, encosta na borda.
              top: BenchAgentsSize.top,
              left: math.max(
                EgeonSpace.s2,
                math.min(
                  EgeonEditorSize.rail +
                      EgeonEditorSize.sidebarFull +
                      EgeonSpace.s2,
                  box.maxWidth - BenchAgentsSize.chat - EgeonSpace.s2,
                ),
              ),
              bottom: EgeonSpace.s3,
              width: BenchAgentsSize.chat,
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: BenchAgentsSize.chat,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: EgeonSpace.s2,
                    children: [
                      if (open != null)
                        Flexible(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(
                              maxHeight: BenchAgentsSize.chatHeight,
                            ),
                            child: _MiniChat(
                              key: ValueKey('mini-chat-${open.id}'),
                              workbenchId: widget.workbenchId,
                              agent: open,
                              face: widget.face,
                              parts: widget.parts,
                              onClose: _close,
                            ),
                          ),
                        ),
                      if (asking != null)
                        GlassSurface(
                          key: const ValueKey('bench-agents-permission'),
                          radius: EgeonRadius.lg,
                          child: ChatPeople(
                            participants: state.participants,
                            child: permissionTray(
                              asking,
                              state,
                              context.read<ChatConversationCubit>(),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static bool _asks(PermissionRequest request, ChatParticipantInfo agent) =>
      request.agent == agent.id || request.address == agent.address;
}

enum _Rank {
  needsYou,
  working,
  idle;

  static _Rank of(ChatParticipantInfo agent) => switch (agent.activity) {
    'asking' || 'failed' => needsYou,
    'working' ||
    'starting' ||
    'retrying' ||
    'background' ||
    'awaiting' => working,
    _ => idle,
  };
}

/// Os agentes da bancada numa linha só (decisão 123): o anel diz o estado de
/// cada um e o clique abre o mini chat. O resto da linha a abre em grade, com o
/// nome e o que cada um faz agora. Precisa de um [BenchAgents] acima.
class AgentsStrip extends StatelessWidget {
  const AgentsStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final bench = context.findAncestorStateOfType<_BenchAgentsState>();
    if (bench == null) return const SizedBox();
    final all = [
      for (final p in context.watch<ChatConversationCubit>().state.participants)
        if (p.isAgent) p,
    ];
    if (all.isEmpty) return const SizedBox();
    // Quem espera você na frente, depois quem trabalha; no mesmo grupo, a
    // ordem do core.
    final agents = [
      for (final rank in _Rank.values) ...all.where((p) => _Rank.of(p) == rank),
    ];
    return ListenableBuilder(
      listenable: Listenable.merge([bench._open, bench._grid]),
      builder: (context, _) {
        final grid = bench._grid.value;
        Widget head(ChatParticipantInfo agent, {required bool named}) => _Head(
          agent: agent,
          named: named,
          selected: agent.id == bench._open.value,
          face: bench.widget.face,
          onPressed: () => bench._toggle(agent),
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s1,
            0,
            EgeonSpace.s1,
            EgeonSpace.s2,
          ),
          child: AnimatedSize(
            duration: egDuration(context, EgeonMotion.fast),
            curve: EgeonMotion.easeStandard,
            alignment: Alignment.topCenter,
            child: grid
                ? _grid(context, bench, agents, head)
                : _line(context, bench, agents, head),
          ),
        );
      },
    );
  }

  Widget _line(
    BuildContext context,
    _BenchAgentsState bench,
    List<ChatParticipantInfo> agents,
    Widget Function(ChatParticipantInfo, {required bool named}) head,
  ) => _toggler(
    context,
    bench,
    height: BenchAgentsSize.head,
    child: LayoutBuilder(
      builder: (context, box) {
        final fit = math.max(1, box.maxWidth ~/ BenchAgentsSize.head);
        // O "+N" ocupa o lugar de uma cabecinha.
        final shown = agents.length <= fit ? agents.length : fit - 1;
        return Row(
          children: [
            for (final agent in agents.take(shown))
              SizedBox(
                width: BenchAgentsSize.head,
                child: head(agent, named: false),
              ),
            if (shown < agents.length)
              Padding(
                padding: const EdgeInsets.only(left: EgeonSpace.s1),
                child: Text(
                  '+${agents.length - shown}',
                  key: const ValueKey('agents-more'),
                  style: EgeonType.label.copyWith(
                    color: context.eg.textSecondary,
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );

  Widget _grid(
    BuildContext context,
    _BenchAgentsState bench,
    List<ChatParticipantInfo> agents,
    Widget Function(ChatParticipantInfo, {required bool named}) head,
  ) => Column(
    key: const ValueKey('agents-grid'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _toggler(
        context,
        bench,
        height: EgeonEditorSize.row,
        child: Text(
          'Agentes',
          style: EgeonType.caption.copyWith(color: context.eg.textSecondary),
        ),
      ),
      // Com agentes demais, a grade rola e a árvore continua à vista.
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: BenchAgentsSize.gridMax),
        child: GridView(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: BenchAgentsSize.columns,
            mainAxisExtent: BenchAgentsSize.cell,
            mainAxisSpacing: EgeonSpace.s1,
            crossAxisSpacing: EgeonSpace.s1,
          ),
          children: [for (final agent in agents) head(agent, named: true)],
        ),
      ),
    ],
  );

  Widget _toggler(
    BuildContext context,
    _BenchAgentsState bench, {
    required double height,
    required Widget child,
  }) {
    final c = context.eg;
    final grid = bench._grid.value;
    return Pressable(
      key: const ValueKey('agents-toggle'),
      semanticLabel: grid ? 'Agentes em linha' : 'Ver todos os agentes',
      onPressed: () => bench._grid.value = !grid,
      builder: (context, s) => Container(
        height: height,
        padding: const EdgeInsets.only(
          left: EgeonSpace.s1,
          right: EgeonSpace.s2,
        ),
        decoration: BoxDecoration(
          color: s.hovered ? EgeonColors.overlay4 : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.lg),
        ),
        child: Row(
          children: [
            Expanded(child: child),
            EgIcon(
              grid ? EgIcons.chevronUp : EgIcons.chevronDown,
              size: EgIconSize.sm,
              color: s.hovered ? c.textPrimary : c.textMuted,
            ),
          ],
        ),
      ),
    );
  }
}

/// Uma cabecinha: só o retrato na linha, com o nome e o estado embaixo na
/// grade.
class _Head extends StatelessWidget {
  const _Head({
    required this.agent,
    required this.named,
    required this.selected,
    required this.face,
    required this.onPressed,
  });

  final ChatParticipantInfo agent;
  final bool named;
  final bool selected;
  final AgentFaceBuilder face;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final signal = activitySignal(c, agent);
    final doing = signal?.$2 ?? 'parado';
    final portrait = SizedBox.square(
      dimension: BenchAgentsSize.ring,
      child: Center(child: _state(face(agent.id, BenchAgentsSize.face))),
    );
    final head = Pressable(
      key: ValueKey('head-${agent.id}'),
      onPressed: onPressed,
      semanticLabel: '${agent.title}: $doing',
      builder: (context, s) => Container(
        height: BenchAgentsSize.head,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s05),
        decoration: BoxDecoration(
          color: selected
              ? c.accentSoft
              : s.hovered
              ? EgeonColors.overlay4
              : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.lg),
        ),
        child: !named
            ? portrait
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  portrait,
                  const SizedBox(height: EgeonSpace.s05),
                  Text(
                    agent.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: ChatPalette.ofId(context, agent.id),
                    ),
                  ),
                  Text(
                    doing,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.caption.copyWith(
                      fontWeight: FontWeight.w400,
                      color: agent.needsAttention
                          ? signal?.$3
                          : c.textSecondary,
                    ),
                  ),
                ],
              ),
      ),
    );
    // Na linha o nome só cabe na dica; na grade, a dica completa o cortado.
    return Tooltip(message: '${agent.title} · $doing', child: head);
  }

  Widget _state(Widget portrait) => switch (agent.activity) {
    'asking' => AttentionRing(round: true, child: portrait),
    'failed' => _Corner(status: Status.danger, child: portrait),
    'working' || 'starting' || 'retrying' => _WorkingRing(child: portrait),
    'background' ||
    'awaiting' => _Corner(status: Status.background, child: portrait),
    'waiting' => _Corner(status: Status.success, child: portrait),
    _ => portrait,
  };
}

/// O sinal do estado no canto do retrato, o mesmo do card.
class _Corner extends StatelessWidget {
  const _Corner({required this.status, required this.child});

  final Status status;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned(
        right: -EgeonSpace.s05,
        bottom: -EgeonSpace.s05,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.eg.obsidian,
            shape: BoxShape.circle,
          ),
          child: Padding(
            padding: const EdgeInsets.all(EgeonSpace.s05),
            child: StatusDot(status, size: StatusDotSize.sm),
          ),
        ),
      ),
    ],
  );
}

/// O giro de quem trabalha, em volta do retrato. O [Spinner] esticado a este
/// tamanho ficaria com o traço grosso.
class _WorkingRing extends StatelessWidget {
  const _WorkingRing({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    alignment: Alignment.center,
    children: [
      RepaintBoundary(
        child: RotationTransition(
          turns: MotionClock.cycle(
            Duration(
              milliseconds: MediaQuery.disableAnimationsOf(context)
                  ? 3200
                  : 1600,
            ),
          ),
          child: CustomPaint(
            size: const Size.square(BenchAgentsSize.ring),
            painter: _RingPainter(context.eg.running),
          ),
        ),
      ),
      child,
    ],
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = EgeonBorder.focus
      ..strokeCap = StrokeCap.round;
    final box = (Offset.zero & size).deflate(EgeonBorder.focus / 2);
    canvas
      ..drawOval(box, paint..color = color.withValues(alpha: 0.18))
      ..drawArc(box, 0, 1.6, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.color != color;
}

/// A conversa com um agente só, por cima do editor. Esc fecha.
class _MiniChat extends StatelessWidget {
  const _MiniChat({
    required this.workbenchId,
    required this.agent,
    required this.face,
    required this.parts,
    required this.onClose,
    super.key,
  });

  final String workbenchId;
  final ChatParticipantInfo agent;
  final AgentFaceBuilder face;
  final MiniChatParts? parts;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final signal = activitySignal(c, agent);
    return CallbackShortcuts(
      bindings: {const SingleActivator(LogicalKeyboardKey.escape): onClose},
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.xl),
          border: Border.all(color: c.line),
          boxShadow: EgeonShadow.glass,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(EgeonRadius.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: BenchAgentsSize.header,
                padding: const EdgeInsets.only(
                  left: EgeonSpace.s3,
                  right: EgeonSpace.s2,
                ),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: c.lineSubtle)),
                ),
                child: Row(
                  spacing: EgeonSpace.s2,
                  children: [
                    face(agent.id, BenchAgentsSize.headerFace),
                    Text(
                      agent.title,
                      style: EgeonType.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: ChatPalette.ofId(context, agent.id),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        signal?.$2 ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.small.copyWith(
                          color: agent.needsAttention
                              ? signal?.$3
                              : c.textSecondary,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('mini-chat-close'),
                      icon: EgIcons.x,
                      tooltip: 'Fechar',
                      compact: true,
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: NodeConversation(
                  workbenchId: workbenchId,
                  nodeId: agent.id,
                  dictates: true,
                  traits: parts?.traitsFor(agent.id),
                  talk: switch (parts?.talk) {
                    final talk? when talk.agent == agent.id => talk,
                    _ => null,
                  },
                  talkStarter: switch (parts) {
                    final parts? => (builder) => parts.talkStarter(
                      agent.id,
                      builder,
                    ),
                    null => null,
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
