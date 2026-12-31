import 'package:flutter/widgets.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/menu_entry.dart';
import '../../../../commons/widgets/side_header.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/sidebar_bench.dart';
import '../../domain/entities/sidebar_filters.dart';
import '../../domain/entities/sidebar_tab.dart';
import '../../domain/entities/sidebar_tree.dart';
import 'bench_actions.dart';
import 'bench_card.dart';
import 'group_actions.dart';
import 'sidebar_commands.dart';
import 'sidebar_drop.dart';
import 'sidebar_filters_panel.dart';
import 'sidebar_item.dart';
import 'sidebar_menus.dart';
import 'sidebar_section.dart';
import 'sidebar_tree_view.dart';

/// Quem monta a casca envolve o cartão da bancada para ele se arrastar até uma
/// divisão da janela.
typedef BenchWrap = Widget Function(SidebarBench bench, Widget child);

/// O menu lateral aberto (decisão 148): em cima, Procurar e as ferramentas;
/// embaixo, rolando juntos, os Duos, "Suas bancadas" (as últimas em que se
/// mexeu) e "Workspaces" (a árvore inteira, em ordem fixa).
class SidebarPanel extends StatefulWidget {
  const SidebarPanel({
    required this.tree,
    required this.tab,
    required this.onTab,
    required this.groups,
    required this.benches,
    required this.commands,
    required this.onDrop,
    required this.onPlan,
    required this.onSearch,
    this.tools,
    this.duos,
    this.taken = const {},
    this.ownerOf,
    this.wrapBench,
    this.onCollapse,
    this.onAppMenu,
    super.key,
  });

  final SidebarTree tree;
  final SidebarTab tab;
  final ValueChanged<SidebarTab> onTab;
  final GroupActions groups;
  final BenchActions benches;
  final SidebarCommands commands;
  final void Function(DragItem item, Drop target) onDrop;
  final PlanDrop onPlan;

  /// "Procurar": a paleta "Ir para…".
  final VoidCallback onSearch;

  /// Skills, Componentes e Templates: são de outras features, e quem compõe a
  /// casca os monta.
  final Widget? tools;

  /// A seção dos Duos, também de outra feature.
  final Widget? duos;

  /// As bancadas que já aparecem na seção dos Duos.
  final Set<String> taken;
  final BenchFace? ownerOf;
  final BenchWrap? wrapBench;
  final VoidCallback? onCollapse;

  /// O menu ☰ do app (fora do macOS): quem o abre recebe o `context` da
  /// barra, que é onde os cubits do app estão.
  final void Function(BuildContext context, Rect anchor)? onAppMenu;

  /// Quantas de "Suas bancadas" aparecem antes de "Ver todas".
  static const shownBenches = 3;

  @override
  State<SidebarPanel> createState() => _SidebarPanelState();
}

class _SidebarPanelState extends State<SidebarPanel> {
  final _filters = ValueNotifier(SidebarFilters.none);
  bool _benchesOpen = true;

  /// "Última atividade" fecha a árvore e mostra todas as suas; dá para mexer
  /// nas duas coisas à mão depois.
  late bool _workspacesOpen = widget.tab == SidebarTab.all;
  late bool _allBenches = widget.tab == SidebarTab.active;

  @override
  void didUpdateWidget(SidebarPanel old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab) {
      _workspacesOpen = widget.tab == SidebarTab.all;
      _allBenches = widget.tab == SidebarTab.active;
      _benchesOpen = _benchesOpen || _allBenches;
    }
    // O popover aberto relê a visão e a árvore: uma cópia nova o reconstrói
    // (fora da construção, que não deixa avisar ouvintes).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _filters.value = SidebarFilters(
        situations: _filters.value.situations,
        workspaceId: _filters.value.workspaceId,
      );
    });
  }

  @override
  void dispose() {
    _filters.dispose();
    super.dispose();
  }

  void _filter(SidebarFilters filters) =>
      setState(() => _filters.value = filters);

  void _filtersPopover(Rect anchor) => showPopover(
    context,
    anchor: anchor,
    placement: PopoverPlacement.bottomEnd,
    width: filtersPanelWidth,
    padding: const EdgeInsets.all(6),
    builder: (_, _) => ListenableBuilder(
      listenable: _filters,
      builder: (_, _) => SidebarFiltersPanel(
        filters: _filters.value,
        onFilters: _filter,
        tab: widget.tab,
        onTab: widget.onTab,
        tree: widget.tree,
      ),
    ),
  );

  void _benchMenu(BuildContext context, SidebarBench bench, Rect anchor) =>
      showMenu(
        context,
        anchor: anchor,
        placement: PopoverPlacement.bottomEnd,
        width: 232,
        items: benchMenu(
          context,
          bench: bench,
          actions: widget.benches,
          commands: widget.commands,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final filters = _filters.value;
    final shown = widget.tree.narrowed(filters);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _top(filters),
        ?widget.tools,
        if (!filters.isEmpty) ...[
          const SizedBox(height: EgeonSpace.s3),
          SidebarFilterSummary(
            count: filters.count,
            onClear: () => _filter(SidebarFilters.none),
          ),
        ],
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?widget.duos,
                _yours(context, shown, filtered: !filters.isEmpty),
                _workspaces(shown, filtered: !filters.isEmpty),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _top(SidebarFilters filters) => Row(
    children: [
      Expanded(
        child: MenuEntry(
          icon: EgIcons.search,
          label: 'Procurar',
          // Fora do macOS o atalho é comprido e o ☰ já toma um lugar.
          shortcut: usesCommandKey ? appShortcutLabel('K') : null,
          wide: true,
          onPressed: widget.onSearch,
        ),
      ),
      _Anchored(
        onPressed: _filtersPopover,
        builder: (open) => SideHeaderButton(
          icon: EgIcons.filter,
          tooltip: switch (filters.count) {
            0 => 'Filtros',
            1 => 'Filtros · 1 ligado',
            final n => 'Filtros · $n ligados',
          },
          selected: !filters.isEmpty,
          onPressed: open,
        ),
      ),
      if (widget.onAppMenu case final onAppMenu?)
        _Anchored(
          onPressed: (anchor) => onAppMenu(context, anchor),
          builder: (open) => SideHeaderButton(
            icon: EgIcons.menu,
            tooltip: 'Menu do app',
            onPressed: open,
          ),
        ),
      if (widget.onCollapse != null)
        SideHeaderButton(
          icon: sideCollapseIcon,
          tooltip: 'Recolher o menu',
          onPressed: widget.onCollapse,
        ),
    ],
  );

  Widget _yours(
    BuildContext context,
    SidebarTree shown, {
    required bool filtered,
  }) {
    final all = [
      for (final bench in [...shown.recent, ...shown.stale])
        if (!widget.taken.contains(bench.id)) bench,
    ];
    final list = _allBenches
        ? all
        : all.take(SidebarPanel.shownBenches).toList();
    final hidden = all.length > SidebarPanel.shownBenches;
    return SidebarSection(
      icon: EgIcons.benches,
      title: 'Suas bancadas',
      open: _benchesOpen,
      onToggle: () => setState(() => _benchesOpen = !_benchesOpen),
      attention: all.fold(0, (sum, b) => sum + b.activity.attention),
      addTooltip: 'Nova bancada',
      onAdd: widget.commands.onCreateBench,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: EgeonSpace.s1,
        children: [
          for (final bench in list)
            KeyedSubtree(
              key: ValueKey('yours-${bench.id}'),
              child: _wrapped(
                bench,
                BenchCard(
                  bench: bench,
                  onPressed: () => widget.benches.onSelect(bench.id),
                  onMenu: (anchor) => _benchMenu(context, bench, anchor),
                ),
              ),
            ),
          if (hidden)
            _More(
              _allBenches ? 'Ver menos' : 'Ver todas',
              onPressed: () => setState(() => _allBenches = !_allBenches),
            ),
          if (all.isEmpty)
            _Note(
              filtered
                  ? 'Nenhuma com esses filtros.'
                  : 'As bancadas em que você mexer aparecem aqui.',
            ),
        ],
      ),
    );
  }

  Widget _wrapped(SidebarBench bench, Widget card) =>
      widget.wrapBench?.call(bench, card) ?? card;

  Widget _workspaces(SidebarTree shown, {required bool filtered}) =>
      SidebarSection(
        icon: EgIcons.workspaces,
        title: 'Workspaces',
        open: _workspacesOpen,
        onToggle: () => setState(() => _workspacesOpen = !_workspacesOpen),
        attention:
            shown.workspaces.fold(0, (sum, w) => sum + w.activity.attention) +
            shown.orphans.fold(0, (sum, b) => sum + b.activity.attention),
        addTooltip: 'Novo workspace',
        onAdd: widget.commands.onCreateWorkspace,
        child: shown.workspaces.isEmpty && shown.orphans.isEmpty
            ? _Note(
                filtered
                    ? 'Nenhuma bancada com esses filtros.'
                    : 'Nenhum workspace. Use + para criar.',
              )
            : SidebarTreeView(
                tree: shown,
                groups: widget.groups,
                benches: widget.benches,
                commands: widget.commands,
                onDrop: widget.onDrop,
                onPlan: widget.onPlan,
                ownerOf: widget.ownerOf,
              ),
      );
}

/// O botão que abre algo embaixo de si: entrega a âncora na hora do clique.
class _Anchored extends StatelessWidget {
  const _Anchored({required this.onPressed, required this.builder});

  final ValueChanged<Rect> onPressed;
  final Widget Function(VoidCallback open) builder;

  @override
  Widget build(BuildContext context) => Builder(
    builder: (context) => builder(() {
      final box = context.findRenderObject()! as RenderBox;
      onPressed(box.localToGlobal(Offset.zero) & box.size);
    }),
  );
}

/// O texto começa onde começam os nomes dos cartões.
const _noteInset = 54.0;

class _More extends StatelessWidget {
  const _More(this.label, {required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: label,
    builder: (context, s) => Container(
      height: MenuEntry.height,
      padding: const EdgeInsets.only(left: _noteInset),
      alignment: Alignment.centerLeft,
      child: Text(
        label,
        style: EgeonType.caption.copyWith(
          color: s.hovered ? context.eg.textPrimary : context.eg.textSecondary,
          decoration: TextDecoration.none,
        ),
      ),
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(MenuEntry.inset, 6, MenuEntry.inset, 6),
    child: Text(
      text,
      style: EgeonType.caption.copyWith(
        color: context.eg.textMuted,
        fontWeight: FontWeight.w400,
        letterSpacing: 0,
        decoration: TextDecoration.none,
      ),
    ),
  );
}
