import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../canvas/domain/entities/canvas_card.dart';
import '../../../node/terminal/presentation/widgets/terminal_body.dart';
import '../cubit/terminal_dock_cubit.dart';

/// [child] com o terminal embaixo, como o do VS Code (decisões 94 e 126):
/// fechado, uma faixa no rodapé com as abas; aberto, a faixa é o topo do
/// painel, com o terminal vivo de um nó da bancada.
/// [child] fica sempre no mesmo lugar da árvore: abrir, fechar e maximizar o
/// painel não remontam a conversa nem o editor.
class TerminalDock extends StatefulWidget {
  const TerminalDock({
    required this.child,
    this.shown = true,
    this.followCanvas = false,
    this.shellsOnly = false,
    this.notice,
    super.key,
  });

  final Widget child;

  /// Falso quando o terminal da bancada já está em outro lugar da tela.
  final bool shown;

  /// Abre no último nó com o foco no canvas (os arquivos).
  final bool followCanvas;

  /// Só os terminais comuns (os arquivos, decisão 123): com os agentes se fala
  /// pelas cabecinhas ao lado.
  final bool shellsOnly;

  /// O que não pode sumir com o terminal ocupando tudo (o pedido de permissão):
  /// só então aparece, no canto de baixo.
  final Widget? notice;

  @override
  State<TerminalDock> createState() => _TerminalDockState();
}

class _TerminalDockState extends State<TerminalDock> {
  final _focus = FocusNode(debugLabel: 'terminal-dock');
  StreamSubscription<void>? _focusRequests;

  /// A faixa e o fio em cima dela.
  static const _strip = EgeonEditorSize.tabBar + EgeonBorder.hairline;

  /// A altura enquanto arrasta; solta, vai ao cubit.
  double? _dragging;

  @override
  void initState() {
    super.initState();
    final dock = context.read<TerminalDockCubit>();
    if (widget.followCanvas) dock.followCanvasFocus();
    // O pedido chega antes de o terminal novo nascer: o foco vai depois do
    // quadro que o monta.
    _focusRequests = dock.focusRequests.listen(
      (_) => WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) _focus.requestFocus();
        })
        ..ensureVisualUpdate(),
    );
  }

  /// Quem publicou o último [toastFloor]: só ele o zera ao sair, para a
  /// bancada que entra não ter o valor apagado pela que sai.
  static _TerminalDockState? _floorOwner;

  /// Fora da montagem: quem ouve pode estar na mesma árvore.
  void _floor(double value) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.shown && !identical(_floorOwner, this)) return;
        _floorOwner = this;
        toastFloor.value = value;
      });

  @override
  void dispose() {
    Future.microtask(() {
      if (!identical(_floorOwner, this)) return;
      _floorOwner = null;
      toastFloor.value = 0;
    });
    unawaited(_focusRequests?.cancel());
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final given = context.watch<TerminalDockCubit>().state;
    final state = widget.shellsOnly ? given.shells : given;
    final open = state is! TerminalDockClosed;
    final full = widget.shown && state is TerminalDockMaximized;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxHeight - EgeonEditorSize.panelAbove;
        final height = math.max(
          math.min(_dragging ?? state.height, room),
          TerminalDockCubit.minHeight,
        );
        final below = !widget.shown
            ? 0.0
            : open
            ? height + EgeonEditorSize.divider
            : _strip;
        _floor(full ? 0 : below);
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              bottom: below,
              child: Offstage(
                offstage: full,
                child: ExcludeFocus(excluding: full, child: widget.child),
              ),
            ),
            if (widget.shown)
              Positioned(
                left: 0,
                right: 0,
                top: full ? 0 : null,
                bottom: 0,
                height: full ? null : below,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!open)
                      SizedBox(
                        height: EgeonBorder.hairline,
                        child: ColoredBox(color: context.eg.line),
                      )
                    else if (!full)
                      _divider(context, box.maxHeight, height),
                    Expanded(
                      // A chave segura o terminal: sem ela, tirar o divisor ao
                      // maximizar o remontaria.
                      key: const ValueKey('terminal-dock-panel'),
                      child: _panel(context, state),
                    ),
                  ],
                ),
              ),
            if (full && widget.notice != null)
              Positioned(
                right: EgeonSpace.s4,
                bottom: EgeonSpace.s4,
                width: math.min(560, box.maxWidth - 2 * EgeonSpace.s4),
                child: GlassSurface(
                  radius: EgeonRadius.lg,
                  padding: const EdgeInsets.all(EgeonSpace.s2),
                  child: widget.notice!,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _divider(BuildContext context, double total, double height) {
    final c = context.eg;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        key: const ValueKey('terminal-dock-divider'),
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => setState(
          () => _dragging = math.max(
            math.min(
              (_dragging ?? height) - d.delta.dy,
              total - EgeonEditorSize.panelAbove,
            ),
            TerminalDockCubit.minHeight,
          ),
        ),
        onVerticalDragEnd: (_) {
          final next = _dragging;
          setState(() => _dragging = null);
          if (next != null) {
            context.read<TerminalDockCubit>().resize(next.roundToDouble());
          }
        },
        child: Container(
          height: EgeonEditorSize.divider,
          decoration: BoxDecoration(
            color: c.obsidian,
            border: Border(top: BorderSide(color: c.line)),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, TerminalDockState state) {
    final c = context.eg;
    final dock = context.read<TerminalDockCubit>();
    final open = state is! TerminalDockClosed;
    final full = state is TerminalDockMaximized;
    final shown = switch (state) {
      TerminalDockShowing(:final terminal) => terminal.id,
      _ => null,
    };
    return ColoredBox(
      key: const ValueKey('terminal-dock'),
      color: c.obsidian,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: EgeonEditorSize.tabBar,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s2),
              child: Row(
                spacing: EgeonSpace.s05,
                children: [
                  Button(
                    key: const ValueKey('terminal-dock-button'),
                    label: 'Terminal',
                    icon: EgIcons.terminal,
                    size: ButtonSize.sm,
                    kind: ButtonKind.ghost,
                    onPressed: dock.toggle,
                  ),
                  Container(
                    width: EgeonBorder.hairline,
                    height: EgeonSpace.s4,
                    margin: const EdgeInsets.symmetric(
                      horizontal: EgeonSpace.s1,
                    ),
                    color: c.line,
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        spacing: EgeonSpace.s05,
                        children: [
                          for (final card in state.terminals)
                            _DockTab(
                              key: ValueKey('terminal-dock-tab-${card.id}'),
                              card: card,
                              active: card.id == shown,
                              onPressed: () => dock.pick(card.id),
                              onClose: card.kind == NodeKind.agent
                                  ? () => dock.closeAgent(card.id)
                                  : null,
                            ),
                          _NewTab(agents: state.closedAgents, dock: dock),
                        ],
                      ),
                    ),
                  ),
                  if (state is TerminalDockShowing)
                    IconButton(
                      key: const ValueKey('terminal-dock-maximize'),
                      icon: full ? EgIcons.chevronDown : EgIcons.chevronUp,
                      tooltip: full
                          ? 'Voltar ao tamanho normal'
                          : 'Ocupar a área toda',
                      compact: true,
                      onPressed: dock.toggleMaximized,
                    ),
                  if (open)
                    IconButton(
                      key: const ValueKey('terminal-dock-close'),
                      icon: EgIcons.x,
                      tooltip: 'Fechar o painel',
                      shortcut: terminalPanelShortcutLabel,
                      compact: true,
                      onPressed: dock.hide,
                    )
                  else
                    IconButton(
                      key: const ValueKey('terminal-dock-open'),
                      icon: EgIcons.chevronUp,
                      tooltip: 'Abrir o terminal',
                      shortcut: terminalPanelShortcutLabel,
                      compact: true,
                      onPressed: dock.toggle,
                    ),
                ],
              ),
            ),
          ),
          if (open) Expanded(child: _body(state)),
        ],
      ),
    );
  }

  Widget _body(TerminalDockState state) => switch (state) {
    TerminalDockShowing(:final screen) => TerminalBody(
      key: ValueKey('terminal-dock-$screen'),
      nodeId: screen,
      focusNode: _focus,
    ),
    TerminalDockEmpty() => const _DockNote(
      'Nenhum terminal aberto. Crie um no + acima.',
    ),
    TerminalDockClosed() => const SizedBox.shrink(),
  };
}

/// O "+" depois das abas: um terminal novo ou o de um agente. Sem agente para
/// abrir, cria direto.
class _NewTab extends StatelessWidget {
  const _NewTab({required this.agents, required this.dock});

  final List<CanvasCard> agents;
  final TerminalDockCubit dock;

  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('terminal-dock-new'),
    icon: EgIcons.plus,
    tooltip: agents.isEmpty ? 'Novo terminal' : 'Abrir um terminal',
    compact: true,
    onPressed: agents.isEmpty
        ? () => unawaited(dock.create())
        : () => showMenu(
            context,
            anchor: globalRectOf(context),
            items: [
              MenuItem(
                'Novo terminal',
                icon: EgIcons.terminal,
                onSelected: () => unawaited(dock.create()),
              ),
              const MenuSeparator(),
              const MenuHeader('Terminal de um agente'),
              for (final card in agents)
                MenuItem(
                  card.title,
                  identity: agentIdentity(card.id, chosen: card.color),
                  onSelected: () => dock.openAgent(card.id),
                ),
            ],
          ),
  );
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.card,
    required this.active,
    required this.onPressed,
    this.onClose,
    super.key,
  });

  final CanvasCard card;
  final bool active;
  final VoidCallback onPressed;

  /// Só a aba de agente fecha: a do terminal comum é o próprio terminal.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final onClose = this.onClose;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: card.title,
      builder: (context, s) => Container(
        height: EgeonSize.controlSm,
        padding: EdgeInsets.only(
          left: EgeonSpace.s3,
          right: onClose == null ? EgeonSpace.s3 : EgeonSpace.s1,
        ),
        decoration: BoxDecoration(
          color: active ? c.steel : null,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
        ),
        child: Row(
          spacing: EgeonSpace.s1,
          children: [
            Text(
              card.title,
              style: EgeonType.small.copyWith(
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active || s.hovered ? c.textPrimary : c.textSecondary,
              ),
            ),
            if (onClose != null)
              Pressable(
                key: ValueKey('terminal-dock-tab-close-${card.id}'),
                onPressed: onClose,
                semanticLabel: 'Tirar ${card.title} do painel',
                builder: (context, s) => SizedBox.square(
                  dimension: EgeonEditorSize.tabClose,
                  child: Center(
                    child: EgIcon(
                      EgIcons.x,
                      size: EgeonEditorSize.iconXs,
                      color: s.hovered ? c.textPrimary : c.textSecondary,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DockNote extends StatelessWidget {
  const _DockNote(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: EgeonType.small.copyWith(color: context.eg.textMuted),
    ),
  );
}
