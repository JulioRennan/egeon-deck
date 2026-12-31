import 'package:flutter/widgets.dart';

import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/eg/status_dot.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/eg/typed_text.dart';
import '../../../../commons/widgets/press_drag.dart';
import '../../../../commons/widgets/workspace_mark.dart';
import '../../../../core/domain/entities/activity_summary.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/sidebar_bench.dart';
import '../../domain/entities/sidebar_tree.dart';
import 'bench_signal.dart';
import 'drag_hooks.dart';
import 'stack_badges.dart';

/// O que um item pede quando o ⋯ ou o botão direito abrem o menu: a âncora em
/// coordenadas globais (o botão, ou o ponto do clique).
typedef ItemMenu = void Function(Rect anchor);

/// O rosto de quem trabalha na bancada, já com o vão até o nome; nas suas, nada.
typedef BenchFace = Widget Function(String benchId);

/// A linha da barra lateral (DS `SidebarItem`) nos três níveis — workspace,
/// projeto e bancada —, com o mesmo corpo: hover `steel`, selecionada com o
/// fundo da cor da bancada, `⋯` que aparece no hover, clique, botão direito e
/// arrasto. Só o miolo muda de nível.
class SidebarItem extends StatefulWidget {
  /// Workspace: a foto (ou a inicial), o nome e a contagem de bancadas; o ponto
  /// laranja diz que algo precisa de você.
  const SidebarItem.workspace({
    required SidebarWorkspace this.workspace,
    required this.onPressed,
    required this.onMenu,
    this.drag,
    super.key,
  }) : project = null,
       bench = null,
       owner = null,
       onAdd = null,
       ownerOf = null,
       kind = SidebarItemKind.workspace;

  /// Projeto: o nome e a contagem; fechado, um ponto diz que algo ali espera
  /// você ou terminou. O `+` cria bancada ali.
  const SidebarItem.project({
    required SidebarProject this.project,
    required SidebarWorkspace this.owner,
    required this.onPressed,
    required this.onMenu,
    required VoidCallback this.onAdd,
    this.drag,
    super.key,
  }) : workspace = null,
       bench = null,
       ownerOf = null,
       kind = SidebarItemKind.project;

  /// Bancada: o nome e, à direita, um sinal só ([BenchSignal]).
  const SidebarItem.bench({
    required SidebarBench this.bench,
    required this.onPressed,
    required this.onMenu,
    this.ownerOf,
    this.drag,
    super.key,
  }) : workspace = null,
       project = null,
       owner = null,
       onAdd = null,
       kind = SidebarItemKind.bench;

  final SidebarItemKind kind;
  final SidebarWorkspace? workspace;
  final SidebarProject? project;
  final SidebarWorkspace? owner;
  final SidebarBench? bench;
  final BenchFace? ownerOf;
  final VoidCallback onPressed;
  final ItemMenu onMenu;
  final VoidCallback? onAdd;

  /// Sem isto a linha não se arrasta.
  final DragHooks? drag;

  static const workspaceHeight = 40.0;
  static const rowHeight = 36.0;

  @override
  State<SidebarItem> createState() => _SidebarItemState();
}

enum SidebarItemKind { workspace, project, bench }

class _SidebarItemState extends State<SidebarItem> {
  bool _hovered = false;
  bool _menuOpen = false;
  final _moreKey = GlobalKey();

  void _openMenu() {
    final box = _moreKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    setState(() => _menuOpen = true);
    widget.onMenu(box.localToGlobal(Offset.zero) & box.size);
    // O menu não avisa que fechou; o ⋯ some quando o cursor sai.
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      if (mounted) setState(() => _menuOpen = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final drag = widget.drag;
    final shown = _hovered || _menuOpen;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (d) => widget.onMenu(
          Rect.fromLTWH(d.globalPosition.dx, d.globalPosition.dy, 0, 0),
        ),
        child: Stack(
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: PressDrag(
                onClick: widget.onPressed,
                onBegin: drag == null
                    ? null
                    : (p) => drag.onBegin(drag.item, p),
                onMove: drag?.onMove,
                onEnd: drag == null
                    ? null
                    : (cancelled) => drag.onEnd(cancelled: cancelled),
                child: _Lifted(
                  lifted: drag?.dimmed ?? false,
                  child: switch (widget.kind) {
                    SidebarItemKind.workspace => _WorkspaceBody(
                      workspace: widget.workspace!,
                      hovered: shown,
                    ),
                    SidebarItemKind.project => _ProjectBody(
                      project: widget.project!,
                      hovered: shown,
                    ),
                    SidebarItemKind.bench => _BenchBody(
                      bench: widget.bench!,
                      owner: widget.ownerOf?.call(widget.bench!.id),
                      hovered: shown,
                    ),
                  },
                ),
              ),
            ),
            if (widget.kind == SidebarItemKind.project)
              Positioned(
                right: 30,
                top: 4,
                child: _Reveal(
                  shown: shown,
                  child: IconButton(
                    icon: EgIcons.plus,
                    tooltip: 'Nova bancada neste projeto',
                    compact: true,
                    onPressed: widget.onAdd,
                  ),
                ),
              ),
            Positioned(
              right: 4,
              top: widget.kind == SidebarItemKind.workspace ? 6 : 4,
              child: KeyedSubtree(
                key: _moreKey,
                child: _Reveal(
                  shown: shown,
                  child: IconButton(
                    icon: EgIcons.more,
                    tooltip: 'Mais ações',
                    compact: true,
                    onPressed: _openMenu,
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

/// O item que está na mão: esmaecido e com a sombra de arrasto.
class _Lifted extends StatelessWidget {
  const _Lifted({required this.lifted, required this.child});

  final bool lifted;
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: lifted ? 0.5 : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        boxShadow: lifted ? EgeonShadow.drag : null,
      ),
      child: child,
    ),
  );
}

/// O botão que só aparece no hover (e fica quando o menu dele está aberto).
class _Reveal extends StatelessWidget {
  const _Reveal({required this.shown, required this.child});

  final bool shown;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedOpacity(
    opacity: shown ? 1 : EgeonOpacity.hoverReveal,
    duration: egDuration(context, EgeonMotion.instant),
    child: IgnorePointer(ignoring: !shown, child: child),
  );
}

TextStyle _text(TextStyle base, Color color, {FontWeight? weight}) =>
    base.copyWith(
      color: color,
      fontWeight: weight,
      decoration: TextDecoration.none,
    );

class _WorkspaceBody extends StatelessWidget {
  const _WorkspaceBody({required this.workspace, required this.hovered});

  final SidebarWorkspace workspace;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final ws = workspace;
    return Container(
      height: SidebarItem.workspaceHeight,
      padding: const EdgeInsets.fromLTRB(7, 0, 10, 0),
      decoration: BoxDecoration(
        color: hovered ? EgeonColors.overlay4 : null,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: Row(
        children: [
          WorkspaceMark(name: ws.name, iconPath: ws.icon, side: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ws.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: _text(
                EgeonType.label,
                c.textPrimary,
                weight: FontWeight.w600,
              ),
            ),
          ),
          _Tail(
            count: ws.benchCount,
            activity: ws.collapsed ? ws.activity : null,
            open: !ws.collapsed,
            hovered: hovered,
          ),
        ],
      ),
    );
  }
}

/// A ponta direita do workspace e do projeto: o ponto (só fechado: aberto, o
/// sinal está na bancada), a contagem e a seta. No hover o ⋯ toma o lugar dela.
class _Tail extends StatelessWidget {
  const _Tail({
    required this.count,
    required this.activity,
    required this.open,
    required this.hovered,
  });

  final int count;
  final ActivitySummary? activity;
  final bool open;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final status = switch (activity?.ring) {
      BenchState.attention => Status.attention,
      BenchState.done => Status.success,
      _ => null,
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (status != null) ...[
          const SizedBox(width: EgeonSpace.s2),
          StatusDot(status, size: StatusDotSize.sm),
        ],
        if (count > 0) ...[
          const SizedBox(width: EgeonSpace.s2),
          Text(
            '$count',
            style: _text(
              EgeonType.monoMeta,
              context.eg.textMuted,
              weight: FontWeight.w400,
            ),
          ),
          const SizedBox(width: EgeonSpace.s2),
          Visibility.maintain(
            visible: !hovered,
            child: _Chevron(open: open),
          ),
        ],
      ],
    );
  }
}

class _Chevron extends StatelessWidget {
  const _Chevron({required this.open});

  final bool open;

  @override
  Widget build(BuildContext context) => AnimatedRotation(
    turns: open ? 0.25 : 0,
    duration: egDuration(context, EgeonMotion.fast),
    child: EgIcon(
      EgIcons.chevronRight,
      size: EgIconSize.xs,
      color: context.eg.textMuted,
    ),
  );
}

class _ProjectBody extends StatelessWidget {
  const _ProjectBody({required this.project, required this.hovered});

  final SidebarProject project;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final p = project;
    final missing = !p.isMulti && !p.pathExists;
    return Container(
      constraints: const BoxConstraints(minHeight: SidebarItem.rowHeight),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: hovered ? EgeonColors.overlay4 : null,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Tooltip(
                  message: missing
                      ? 'caminho não existe — ${p.path}'
                      : p.isMulti
                      ? p.joins.join(' + ')
                      : p.path,
                  child: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _text(
                      EgeonType.small,
                      missing ? c.danger : c.textPrimary,
                      weight: FontWeight.w400,
                    ),
                  ),
                ),
                StackBadges(p.stacks),
              ],
            ),
          ),
          if (missing) ...[
            const SizedBox(width: EgeonSpace.s2),
            EgIcon(EgIcons.alert, size: EgIconSize.sm, color: c.danger),
          ],
          // No hover o `+` entra no lugar da contagem.
          Visibility.maintain(
            visible: !hovered,
            child: _Tail(
              count: p.benches.length,
              activity: p.collapsed ? p.activity : null,
              open: !p.collapsed,
              hovered: hovered,
            ),
          ),
        ],
      ),
    );
  }
}

class _BenchBody extends StatelessWidget {
  const _BenchBody({required this.bench, required this.hovered, this.owner});

  final SidebarBench bench;
  final Widget? owner;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final selected = bench.selected;
    final color = BenchIdentity.of(bench.color).color(c);
    return Container(
      height: SidebarItem.rowHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: selected
            ? color.withValues(alpha: 0.12)
            : hovered
            ? EgeonColors.overlay4
            : null,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: Row(
        children: [
          ?owner,
          Expanded(
            child: TypedText(
              bench.name,
              key: ValueKey('bench-name-${bench.id}'),
              typing: bench.autoName,
              maxLines: 1,
              style: _text(
                EgeonType.small,
                bench.removing
                    ? c.textDisabled
                    : !bench.pathExists
                    ? c.danger
                    : c.textPrimary,
                weight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          const SizedBox(width: EgeonSpace.s2),
          // No hover o ⋯ aparece no mesmo lugar.
          Visibility.maintain(visible: !hovered, child: BenchSignal(bench)),
        ],
      ),
    );
  }
}

/// A gaveta dos guardados: aparece sempre, mesmo vazia, porque é o alvo para
/// onde se arrasta o primeiro projeto.
class DrawerRow extends StatelessWidget {
  const DrawerRow({
    required this.count,
    required this.open,
    required this.onToggle,
    super.key,
  });

  final int count;
  final bool open;
  final VoidCallback onToggle;

  static const height = 28.0;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final label = count == 0 ? 'Gaveta vazia' : 'Gaveta · $count';
    // Vazia não abre nada: fica ali como alvo de queda.
    return Pressable(
      onPressed: count > 0 ? onToggle : null,
      semanticLabel: count == 0
          ? 'Gaveta de projetos guardados, vazia'
          : 'Gaveta de projetos guardados, $count',
      builder: (context, s) {
        final color = (s.hovered || s.pressed) && count > 0
            ? c.textSecondary
            : c.textMuted;
        return SizedBox(
          height: height,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: (s.hovered || s.pressed) && count > 0
                  ? EgeonColors.overlay2
                  : null,
              borderRadius: BorderRadius.circular(EgeonRadius.sm),
            ),
            child: Row(
              children: [
                // O ícone fica 30 à direita da borda (alinhado ao nome do
                // projeto); com projetos guardados, a seta cabe no recuo.
                if (count > 0) ...[
                  const SizedBox(width: 10),
                  _Chevron(open: open),
                  const SizedBox(width: EgeonSpace.s2),
                ] else
                  const SizedBox(width: 30),
                EgIcon(EgIcons.archive, size: EgIconSize.sm, color: color),
                const SizedBox(width: EgeonSpace.s2),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: _text(
                      EgeonType.caption,
                      color,
                      weight: FontWeight.w500,
                    ).copyWith(letterSpacing: 0),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
