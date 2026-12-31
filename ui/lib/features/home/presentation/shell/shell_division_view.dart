import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/preview_slot.dart';
import '../../../../commons/widgets/shell_layers.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../duo/presentation/widgets/duo_strip.dart';
import '../../../files/presentation/cubit/files_cubit.dart';
import '../../../files/presentation/page/files_scope.dart';
import '../../../tabs/domain/entities/workbench_tab.dart';
import '../../domain/entities/shell_snapshot.dart';
import '../cubit/panel_drag_cubit.dart';
import '../cubit/panel_reveal_cubit.dart';
import '../cubit/shell_cubit.dart';
import '../widgets/bench_division.dart';
import '../widgets/bench_preview.dart';
import '../widgets/panel_row.dart';
import '../widgets/shell_curtains.dart';
import '../widgets/terminal_dock_scope.dart';
import '../widgets/usage_corner.dart';
import 'panel_reveal.dart';
import 'shell_actions.dart';

/// O conteúdo de cada painel (decisão 102). Quem é dono de cada um é a feature
/// dele; sem bancada, o canvas mostra o começo.
class ShellPanels {
  const ShellPanels({
    required this.canvas,
    required this.chat,
    required this.files,
  });

  final Widget Function(BuildContext context, Workbench? bench) canvas;
  final Widget Function(BuildContext context, Workbench bench) chat;
  final Widget Function(BuildContext context, Workbench bench) files;

  Widget build(BuildContext context, Workbench bench, PanelKind kind) =>
      switch (kind) {
        PanelKind.canvas => Stack(
          fit: StackFit.expand,
          children: [
            canvas(context, bench),
            const ShellLayers(inset: ShellLayers.canvasMargin),
          ],
        ),
        PanelKind.chat => chat(context, bench),
        PanelKind.files => files(context, bench),
      };
}

/// Os arquivos da bancada (o mesmo grupo de editores nos três painéis e os
/// atalhos ⌘⇧E e ⌘P) e o painel do terminal dela, para [child].
class BenchScope extends StatelessWidget {
  const BenchScope({required this.bench, required this.child, super.key});

  final Workbench bench;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final shell = context.read<ShellCubit>();
    final panels = bench.panels;
    return PreviewSlot(
      builder: benchPreviewView,
      child: TerminalDockScope(
        workbenchId: bench.id,
        enabled:
            panels.isOpen(PanelKind.chat) || panels.isOpen(PanelKind.files),
        child: FilesScope(
          workbenchId: bench.id,
          full: panels.isOpen(PanelKind.files),
          onShowChat: () => shell.showPanel(PanelKind.chat, benchId: bench.id),
          child: child,
        ),
      ),
    );
  }
}

/// Uma bancada à vista: a moldura e os painéis lado a lado. Clicar nela a põe
/// em foco. Precisa de um [BenchScope] acima quando está sozinha na janela.
class ShellDivisionView extends StatefulWidget {
  const ShellDivisionView({
    required this.division,
    required this.panels,
    required this.actions,
    this.index = 0,
    this.split = false,
    this.focused = true,
    super.key,
  });

  final ShellDivision division;
  final ShellPanels panels;
  final ShellActions actions;
  final int index;
  final bool split;
  final bool focused;

  @override
  State<ShellDivisionView> createState() => _ShellDivisionViewState();
}

class _ShellDivisionViewState extends State<ShellDivisionView> {
  /// O último de cada painel, com o que o montou. A árvore chega a cada mudança
  /// de qualquer bancada (e o arrasto da divisória reconstrói a fila a cada
  /// quadro): devolver a mesma instância faz o Flutter pular o painel inteiro,
  /// que só se refaz quando a bancada muda.
  final _kept = <PanelKind, (Object, Widget)>{};

  @override
  void didUpdateWidget(ShellDivisionView old) {
    super.didUpdateWidget(old);
    if (old.panels != widget.panels) _kept.clear();
  }

  // O `context` entra na chave: os painéis guardam o dele em callbacks.
  Widget _panel(BuildContext context, PanelKind kind) {
    final ShellDivision(:bench, :projectName) = widget.division;
    final deps = (
      context,
      bench,
      kind == PanelKind.canvas ? projectName : null,
    );
    if (_kept[kind] case (final built, final panel) when built == deps) {
      return panel;
    }
    final panel = widget.panels.build(context, bench, kind);
    _kept[kind] = (deps, panel);
    return panel;
  }

  @override
  Widget build(BuildContext context) {
    final shell = context.read<ShellCubit>();
    final drag = context.read<PanelDragCubit>();
    final division = widget.division;
    final ShellDivision(:bench, :banner, :busy, :lock) = division;
    final panels = bench.panels;
    final row = BlocBuilder<PanelDragCubit, PanelDragState>(
      builder: (context, dragState) {
        final mine = dragState is PanelDragging && dragState.benchId == bench.id
            ? dragState
            : null;
        final swap = dragState is PanelSwapping && dragState.benchId == bench.id
            ? dragState
            : null;
        final reveal = context.read<PanelRevealCubit>();
        return BlocBuilder<PanelRevealCubit, PanelRevealState>(
          builder: (context, shown) => PanelRow(
            revealed: shown.shows(bench.id),
            onHeader: (inside) =>
                inside ? reveal.enterHeaders(bench.id) : reveal.leaveHeaders(),
            panels: panels,
            filesWidth: context.select((FilesCubit f) => f.layout.sideWidth),
            builder: _panel,
            onDragStart: (p) {
              reveal.hide();
              drag.startSwap(bench.id, p);
            },
            onDragEnd: drag.end,
            onClose: (p) => shell.togglePanel(p, benchId: bench.id),
            swapping: swap?.panel,
            swapTarget: swap?.target,
            onHoverPanel: drag.hoverPanel,
            onSwap: (a, b) {
              drag.end();
              shell.swapPanels(bench.id, a, b);
            },
            onResize: ({chat, files}) =>
                shell.resizePanels(bench.id, chat: chat, files: files),
            dragging: mine?.panel,
            dragSlot: mine?.slot,
            onHoverSlot: drag.hover,
            onCancelDrag: drag.end,
            onDrop: (p, slot) {
              drag.end();
              shell.placePanel(bench.id, p, slot);
            },
          ),
        );
      },
    );
    final framed = DivisionFrame(
      colorName: bench.color,
      split: widget.split,
      focused: widget.focused,
      beside: !shell.collapsed,
      header: widget.split
          ? PanelReveal(
              benchId: bench.id,
              child: DivisionBar(
                division: division,
                shortcuts: widget.focused,
                onPickBench: () {
                  shell.focus(bench.id);
                  widget.actions.goTo();
                },
                onToggle: (p, {required solo}) =>
                    shell.togglePanel(p, benchId: bench.id, solo: solo),
                onDragStart: (p) => drag.start(bench.id, p),
                onDragEnd: drag.end,
                onClose: () => shell.splitClose(bench.id),
                cost: UsageCorner(
                  workbenchId: bench.id,
                  clock: division.clock,
                  flat: true,
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DuoStrip(
            workbench: bench.id,
            onJob: (duo, job) => widget.actions.openDuo(duo, job: job),
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // A prévia do agente fica à direita dos painéis, fora deles:
                // trocar de painel não a fecha (decisão 101).
                BenchPreview(
                  child: KeyedSubtree(
                    key: const ValueKey('shell-content'),
                    child: row,
                  ),
                ),
                if (banner != null)
                  ShellBanner(banner, top: ShellBanner.belowCanvasBars),
                if (busy != null) BusyCurtain(busy),
                if (lock != null)
                  AccessCurtain(
                    lock: lock,
                    onOpenSettings: shell.openSettings,
                    onAskAgain: shell.askAccessAgain,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    final target = Listener(
      // Clicar numa divisão a põe em foco: a bancada dela vai à frente.
      onPointerDown: widget.split ? (_) => shell.focus(bench.id) : null,
      // O tile do trilho abre a bancada dele aqui; a barra de outra divisão
      // troca as duas de lugar.
      child: DragTarget<Object>(
        onWillAcceptWithDetails: (d) => switch (d.data) {
          WorkbenchTab() => true,
          DivisionDrag(:final benchId) => benchId != bench.id,
          _ => false,
        },
        onAcceptWithDetails: (d) => switch (d.data) {
          WorkbenchTab(:final String id) ||
          DivisionDrag(
            benchId: final String id,
          ) => shell.splitPlace(id, widget.index),
          _ => null,
        },
        builder: (context, over, _) => Stack(
          fit: StackFit.expand,
          children: [framed, if (over.isNotEmpty) const _DropHere()],
        ),
      ),
    );
    // Sozinha na janela, quem dá os escopos é a casca inteira: o cabeçalho
    // também os lê (o botão do terminal).
    return widget.split ? BenchScope(bench: bench, child: target) : target;
  }
}

/// O realce "solte aqui" de uma divisão com um tile da barra por cima.
class _DropHere extends StatelessWidget {
  const _DropHere();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return IgnorePointer(
      child: DecoratedBox(
        key: const ValueKey('division-drop'),
        decoration: BoxDecoration(
          color: c.accent.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(DivisionFrame.radius),
          border: Border.all(color: c.accent, width: 2),
        ),
      ),
    );
  }
}
