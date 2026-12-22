import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../core/domain/entities/workbench_node.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../canvas/domain/entities/canvas_card.dart';
import '../../../node/terminal/presentation/widgets/terminal_body.dart';
import '../cubit/terminal_dock_cubit.dart';

/// [child] com o painel do terminal embaixo, como o do VS Code (decisão 94):
/// o terminal vivo de um nó da bancada, com teclado, e as abas dos outros.
/// [child] fica sempre no mesmo lugar da árvore: abrir e fechar o painel não
/// remonta a conversa nem o editor.
class TerminalDock extends StatefulWidget {
  const TerminalDock({
    required this.child,
    this.follow,
    this.shownAbove,
    super.key,
  });

  final Widget child;

  /// O agente da conversa aberta (o chat): o painel passa a ele quando ele
  /// muda. Sem ele, o último nó com o foco no canvas (os arquivos).
  final String? follow;

  /// A tela de terminal que já está em [child] (o shell no lugar da thread):
  /// duas vistas da mesma tela brigariam pelo tamanho do pty, então o painel
  /// não abre a segunda.
  final String? shownAbove;

  @override
  State<TerminalDock> createState() => _TerminalDockState();
}

class _TerminalDockState extends State<TerminalDock> {
  final _focus = FocusNode(debugLabel: 'terminal-dock');
  StreamSubscription<void>? _focusRequests;

  /// A altura enquanto arrasta; solta, vai ao cubit.
  double? _dragging;

  @override
  void initState() {
    super.initState();
    final dock = context.read<TerminalDockCubit>();
    _follow(dock);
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

  @override
  void didUpdateWidget(TerminalDock old) {
    super.didUpdateWidget(old);
    if (old.follow != widget.follow) _follow(context.read());
  }

  void _follow(TerminalDockCubit dock) {
    final follow = widget.follow;
    if (follow != null) {
      dock.follow(follow);
    } else {
      dock.followCanvasFocus();
    }
  }

  @override
  void dispose() {
    unawaited(_focusRequests?.cancel());
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<TerminalDockCubit>().state;
    return LayoutBuilder(
      builder: (context, box) {
        final room = box.maxHeight - EgeonEditorSize.panelAbove;
        final height = math.max(
          math.min(_dragging ?? state.height, room),
          TerminalDockCubit.minHeight,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: widget.child),
            if (state is! TerminalDockClosed) ...[
              _divider(context, box.maxHeight, height),
              SizedBox(height: height, child: _panel(context, state)),
            ],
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
          alignment: Alignment.center,
          child: Container(
            width: EgeonEditorSize.grip,
            height: 2,
            decoration: BoxDecoration(
              color: c.lineStrong,
              borderRadius: BorderRadius.circular(EgeonSpace.s05),
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, TerminalDockState state) {
    final c = context.eg;
    final dock = context.read<TerminalDockCubit>();
    final shown = switch (state) {
      TerminalDockShowing(:final terminal) => terminal.id,
      _ => null,
    };
    return ColoredBox(
      key: const ValueKey('terminal-dock'),
      color: c.carbon,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: EgeonEditorSize.tabBar,
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.lineSubtle)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final card in state.terminals)
                          _DockTab(
                            key: ValueKey('terminal-dock-tab-${card.id}'),
                            card: card,
                            active: card.id == shown,
                            onPressed: () => dock.pick(card.id),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: EgeonSpace.s1,
                  ),
                  child: IconButton(
                    key: const ValueKey('terminal-dock-close'),
                    icon: EgIcons.x,
                    tooltip: 'Fechar o terminal',
                    shortcut: terminalPanelShortcutLabel,
                    compact: true,
                    onPressed: dock.hide,
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _body(context, state)),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, TerminalDockState state) =>
      switch (state) {
        TerminalDockShowing(:final screen) when screen == widget.shownAbove =>
          const _DockNote('Este terminal já está aberto na conversa, acima.'),
        TerminalDockShowing(:final screen) => TerminalBody(
          key: ValueKey('terminal-dock-$screen'),
          nodeId: screen,
          focusNode: _focus,
        ),
        TerminalDockEmpty() => const _DockNote(
          'Esta bancada não tem terminal. Crie um no canvas.',
        ),
        TerminalDockClosed() => const SizedBox.shrink(),
      };
}

class _DockTab extends StatelessWidget {
  const _DockTab({
    required this.card,
    required this.active,
    required this.onPressed,
    super.key,
  });

  final CanvasCard card;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: card.title,
      builder: (context, s) => Container(
        height: EgeonEditorSize.tabBar,
        padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s3),
        decoration: BoxDecoration(
          color: active ? c.graphite : EgeonColors.clear,
          border: Border(right: BorderSide(color: c.lineSubtle)),
        ),
        child: Row(
          spacing: EgeonSpace.s2,
          children: [
            EgIcon(
              card.kind == NodeKind.agent ? EgIcons.agent : EgIcons.terminal,
              size: EgeonSize.iconSm,
              color: active ? c.textPrimary : c.textSecondary,
            ),
            Text(
              card.title,
              style: EgeonType.small.copyWith(
                color: active || s.hovered ? c.textPrimary : c.textSecondary,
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
