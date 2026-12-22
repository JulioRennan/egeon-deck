import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/side_header.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/sidebar_tab.dart';

/// O cabeçalho da gaveta, numa linha só (a v3, `Sidebar`): as abas Todas N |
/// Recentes N com o sublinhado que desliza (e o ponto de atenção na Recentes
/// quando alguém espera), e à direita buscar, filtrar, novo e recolher a
/// gaveta. Buscar troca as abas pelo campo, na mesma linha; fecha com Esc ou
/// com o ✕. Um fio embaixo, de borda a borda.
class SidebarHeader extends StatelessWidget {
  const SidebarHeader({
    required this.tab,
    required this.onTab,
    required this.allCount,
    required this.activeCount,
    required this.wantsAttention,
    required this.searching,
    required this.onToggleSearch,
    required this.query,
    required this.onQuery,
    required this.onNew,
    required this.onFilters,
    this.filterCount = 0,
    this.searchFocus,
    this.onCollapse,
    this.onAppMenu,
    super.key,
  });

  final SidebarTab tab;
  final ValueChanged<SidebarTab> onTab;
  final int allCount;
  final int activeCount;
  final bool wantsAttention;
  final bool searching;
  final VoidCallback onToggleSearch;
  final TextEditingController query;
  final ValueChanged<String> onQuery;
  final FocusNode? searchFocus;

  /// O botão de filtros: a âncora para o popover e quantos estão ligados.
  final ValueChanged<Rect> onFilters;
  final int filterCount;

  /// "Novo": a âncora do botão, para abrir o menu embaixo dele.
  final ValueChanged<Rect> onNew;

  /// Recolher a gaveta (`Recolher barra lateral`); sem ele o botão não
  /// aparece (a barra fora da gaveta).
  final VoidCallback? onCollapse;

  /// O menu ☰ do app, fora do macOS (decisão 55): a âncora do botão, para o
  /// menu abrir embaixo dele. Sem ele o botão não aparece.
  final ValueChanged<Rect>? onAppMenu;

  /// A altura da linha das abas e dos botões.
  static const tabHeight = SideTabs.height;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final newKey = GlobalKey();
    final filterKey = GlobalKey();
    final menuKey = GlobalKey();
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          EgeonSpace.s2,
          EgeonSpace.s2,
          10,
          EgeonSpace.s2,
        ),
        child: Row(
          children: [
            Expanded(
              child: searching
                  ? SideSearchField(
                      query: query,
                      placeholder: 'Buscar bancada ou projeto',
                      focus: searchFocus,
                      onQuery: onQuery,
                      onClose: onToggleSearch,
                    )
                  : SideTabs(
                      semanticLabel: 'Visão das bancadas',
                      selected: tab == SidebarTab.active ? 1 : 0,
                      onSelect: (i) =>
                          onTab(i == 1 ? SidebarTab.active : SidebarTab.all),
                      tabs: [
                        SideTab(
                          key: const ValueKey('tab-all'),
                          label: 'Todas',
                          count: allCount,
                        ),
                        SideTab(
                          key: const ValueKey('tab-active'),
                          label: 'Recentes',
                          count: activeCount,
                          attention: wantsAttention,
                        ),
                      ],
                    ),
            ),
            const SizedBox(width: EgeonSpace.s1),
            if (!searching) ...[
              SideHeaderButton(
                icon: EgIcons.search,
                tooltip: 'Buscar bancada ou projeto',
                onPressed: onToggleSearch,
              ),
              const SizedBox(width: EgeonSpace.s1),
            ],
            KeyedSubtree(
              key: filterKey,
              child: SideHeaderButton(
                icon: EgIcons.filter,
                tooltip: filterCount == 0
                    ? 'Filtros'
                    : filterCount == 1
                    ? 'Filtros · 1 ligado'
                    : 'Filtros · $filterCount ligados',
                selected: filterCount > 0,
                badge: filterCount > 0 ? _FilterBadge(filterCount) : null,
                onPressed: () {
                  final box =
                      filterKey.currentContext!.findRenderObject()!
                          as RenderBox;
                  onFilters(box.localToGlobal(Offset.zero) & box.size);
                },
              ),
            ),
            const SizedBox(width: EgeonSpace.s1),
            KeyedSubtree(
              key: newKey,
              child: SideHeaderButton(
                icon: EgIcons.plus,
                iconSize: 14,
                tooltip: 'Novo',
                onPressed: () {
                  final box =
                      newKey.currentContext!.findRenderObject()! as RenderBox;
                  onNew(box.localToGlobal(Offset.zero) & box.size);
                },
              ),
            ),
            if (onAppMenu != null) ...[
              const SizedBox(width: EgeonSpace.s1),
              KeyedSubtree(
                key: menuKey,
                child: SideHeaderButton(
                  icon: _menuIcon,
                  tooltip: 'Menu do app',
                  onPressed: () {
                    final box =
                        menuKey.currentContext!.findRenderObject()!
                            as RenderBox;
                    onAppMenu!(box.localToGlobal(Offset.zero) & box.size);
                  },
                ),
              ),
            ],
            if (onCollapse != null) ...[
              const SizedBox(width: EgeonSpace.s1),
              SideHeaderButton(
                icon: sideCollapseIcon,
                tooltip: 'Recolher barra lateral',
                onPressed: onCollapse,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Os três traços do ☰. Fica aqui e não em `EgIcons`, que espelha os nomes do
/// DS: o ☰ só existe fora do macOS.
const _menuIcon = EgIconData('menu', [EgPath('M3 4.5h10M3 8h10M3 11.5h10')]);

/// O selo de filtros ligados: 14, `accent`, número em mono 10 w600.
class _FilterBadge extends StatelessWidget {
  const _FilterBadge(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.accent,
        borderRadius: BorderRadius.circular(7),
      ),
      child: SizedBox(
        height: 14,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 14),
          child: Center(
            widthFactor: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                '$count',
                style: EgeonType.monoMeta.copyWith(
                  color: c.obsidian,
                  fontSize: 10,
                  height: 1,
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
