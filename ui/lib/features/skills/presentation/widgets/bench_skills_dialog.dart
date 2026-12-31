import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/dashed_ring.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/form_dialog.dart';
import '../../../../commons/widgets/library_row.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import 'package:egeon_client/features/skills/domain/entities/node_skills.dart';
import 'package:egeon_client/features/skills/domain/entities/skill_entry.dart';
import 'package:egeon_client/features/skills/domain/entities/skills_board.dart';
import '../cubit/skills_cubit.dart';
import 'agent_faces.dart';
import 'bench_installed.dart';
import 'bench_skills.dart';
import 'bench_skills_add.dart';
import 'skill_drag.dart';
import 'package:egeon_ds/commons/widgets/skill_item.dart';
import 'skill_open.dart';
import 'skill_tiles.dart';
import 'skills_failures.dart';

/// A janela "Skills da bancada" (decisão 120): cada agente com o equipamento
/// dele, e à esquerda o que vale para todos.
Future<void> showBenchSkills(
  BuildContext context, {
  required String workbenchId,
  required String benchName,
  AgentFaces faces = const AgentFaces(),
}) => showFormDialog<void>(
  context,
  barrierColor: EgeonColors.veil,
  builder: (context, close) => BlocProvider(
    // Um quadro próprio: o painel que a abriu pode fechar antes dela.
    create: (_) => inject<SkillsCubit>(workbenchId),
    child: SkillsFailures(
      child: _BenchSkillsWindow(
        benchName: benchName,
        faces: faces,
        onClose: close,
      ),
    ),
  ),
);

/// As medidas da janela. Com muitos agentes ou muitas skills em um só, o item
/// encolhe e perde o nome, que passa a aparecer com o ponteiro em cima.
enum _Density {
  roomy(
    window: Size(1160, 780),
    column: 272,
    gap: EgeonSpace.s4,
    padding: EdgeInsets.fromLTRB(14, 14, 14, 12),
    item: 56,
    inherited: 30,
  ),
  compact(
    window: Size(1360, 820),
    column: 236,
    gap: EgeonSpace.s3,
    padding: EdgeInsets.all(12),
    item: 40,
    inherited: 24,
  );

  const _Density({
    required this.window,
    required this.column,
    required this.gap,
    required this.padding,
    required this.item,
    required this.inherited,
  });

  factory _Density.of(BenchSkills bench) {
    final nodes = bench.board.nodes;
    return nodes.length > 4 || nodes.any((n) => bench.own(n).length > 7)
        ? compact
        : roomy;
  }

  final Size window;
  final double column;
  final double gap;
  final EdgeInsets padding;
  final double item;
  final double inherited;

  static int columns(int agents) => agents <= 4
      ? 2
      : agents <= 6
      ? 3
      : 4;
}

/// Uma skill no ar dentro da janela: [from] é o agente dono, ou nulo se ela
/// vale para todos.
class _BenchDrag {
  _BenchDrag(this.name, {this.from});

  final String name;
  final String? from;
  final ValueNotifier<String?> target = ValueNotifier(null);
}

class _BenchSkillsWindow extends StatefulWidget {
  const _BenchSkillsWindow({
    required this.benchName,
    required this.faces,
    required this.onClose,
  });

  final String benchName;
  final AgentFaces faces;
  final VoidCallback onClose;

  @override
  State<_BenchSkillsWindow> createState() => _BenchSkillsWindowState();
}

class _BenchSkillsWindowState extends State<_BenchSkillsWindow> {
  /// Escolhendo da biblioteca, no lugar do quadro; [node], para quem.
  ({String? node})? _adding;

  /// A skill com o ponteiro em cima, no quadro compacto: a mesma acende nos
  /// outros agentes.
  String? _hovered;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final board = context.watch<SkillsCubit>().state.board;
    final bench = board == null ? null : BenchSkills(board);
    final density = bench == null ? _Density.roomy : _Density.of(bench);
    final window = MediaQuery.sizeOf(context);
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Skills da bancada',
      child: Container(
        width: math.min(density.window.width, window.width - EgeonSpace.s12),
        height: math.min(density.window.height, window.height - EgeonSpace.s12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.graphite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: EgeonColors.overlay10),
          boxShadow: EgeonShadow.window,
        ),
        child: bench == null
            ? const Center(child: Spinner())
            : switch (_adding) {
                final adding? => BenchSkillsAdd(
                  bench: bench,
                  node: adding.node,
                  faces: widget.faces,
                  onDone: () => setState(() => _adding = null),
                ),
                null => _table(context, bench, density),
              },
      ),
    );
  }

  void _add([String? node]) => setState(() => _adding = (node: node));

  Widget _table(BuildContext context, BenchSkills bench, _Density density) {
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s6,
            EgeonSpace.s5,
            EgeonSpace.s5,
            EgeonSpace.s4,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: EgeonSpace.s05,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: 'Skills da bancada ',
                        children: [
                          TextSpan(
                            text: widget.benchName,
                            style: TextStyle(color: c.textSecondary),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: skillTitle(context),
                    ),
                    Text(
                      'Arraste um item para outro agente, ou clique nele para '
                      'ver as opções.',
                      style: EgeonType.small.copyWith(
                        height: 18 / 13,
                        color: c.textSecondary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Button(
                key: const ValueKey('bench-skills-add'),
                label: 'Adicionar da biblioteca',
                icon: EgIcons.plus,
                kind: ButtonKind.primary,
                flat: true,
                onPressed: _add,
              ),
              const SizedBox(width: 10),
              SkillIconButton(
                key: const ValueKey('bench-skills-close'),
                icon: EgIcons.x,
                tooltip: 'Fechar',
                onPressed: widget.onClose,
              ),
            ],
          ),
        ),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              EgeonSpace.s6,
              EgeonSpace.s1,
              EgeonSpace.s6,
              EgeonSpace.s5,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: density.column,
                  child: _Everyone(bench: bench, onAdd: _add),
                ),
                const SizedBox(width: EgeonSpace.s4),
                Expanded(
                  child: bench.board.nodes.isEmpty
                      ? Center(
                          child: Text(
                            'Nenhum agente nesta bancada.',
                            style: libraryText(context),
                          ),
                        )
                      : _agents(bench, density),
                ),
              ],
            ),
          ),
        ),
        const _Legend(),
      ],
    );
  }

  Widget _agents(BenchSkills bench, _Density density) {
    final nodes = bench.board.nodes;
    final columns = _Density.columns(nodes.length);
    final rows = (nodes.length / columns).ceil();
    return LayoutBuilder(
      builder: (context, box) {
        final width = (box.maxWidth - (columns - 1) * density.gap) / columns;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            // Linhas da mesma altura, que dividem a janela e crescem juntas
            // quando um agente tem mais do que cabe.
            child: IntrinsicHeight(
              child: Column(
                spacing: density.gap,
                children: [
                  for (var row = 0; row < rows; row++)
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: density.gap,
                        children: [
                          for (final n
                              in nodes.skip(row * columns).take(columns))
                            SizedBox(
                              width: width,
                              child: _AgentCard(
                                key: ValueKey('bench-agent-${n.node}'),
                                bench: bench,
                                node: n,
                                density: density,
                                width: width,
                                faces: widget.faces,
                                hovered: _hovered,
                                onHover: (name) =>
                                    setState(() => _hovered = name),
                                onAdd: () => _add(n.node),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Onde soltar dentro da janela: a borda acende com uma skill em cima.
class _DropZone extends StatelessWidget {
  const _DropZone({
    required this.hint,
    required this.accepts,
    required this.onDrop,
    required this.color,
    required this.border,
    required this.padding,
    required this.child,
  });

  /// O que a etiqueta do arrasto diz sobre esta zona.
  final String hint;
  final bool Function(_BenchDrag drag) accepts;
  final ValueChanged<_BenchDrag> onDrop;
  final Color? color;
  final Color border;
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return DragTarget<_BenchDrag>(
      onWillAcceptWithDetails: (details) {
        if (!accepts(details.data)) return false;
        details.data.target.value = hint;
        return true;
      },
      onLeave: (drag) {
        if (drag?.target.value == hint) drag?.target.value = null;
      },
      onAcceptWithDetails: (details) => onDrop(details.data),
      builder: (context, over, _) => Container(
        padding: padding,
        decoration: BoxDecoration(
          color: over.isEmpty
              ? color
              : Color.alphaBlend(
                  c.accent.withValues(alpha: 0.08),
                  color ?? c.graphite,
                ),
          borderRadius: BorderRadius.circular(EgeonRadius.xl),
          border: Border.all(color: over.isEmpty ? border : c.accent),
        ),
        child: child,
      ),
    );
  }
}

class _BenchDraggable extends StatelessWidget {
  const _BenchDraggable({
    required this.board,
    required this.name,
    required this.child,
    this.from,
  });

  final SkillsBoard board;
  final String name;
  final String? from;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final drag = _BenchDrag(name, from: from);
    return Draggable<_BenchDrag>(
      data: drag,
      dragAnchorStrategy: SkillDragLabel.anchor,
      feedback: SkillDragLabel(
        name: name,
        figure: skillFigure(board, name),
        target: drag.target,
      ),
      childWhenDragging: Opacity(opacity: 0.45, child: child),
      child: child,
    );
  }
}

/// Um item que abre o menu dele no clique, a [top] do alto: com [left], dali
/// para a direita; sem, encostado na direita. Aberto, o item fica aceso.
class _MenuAnchor extends StatefulWidget {
  const _MenuAnchor({
    required this.label,
    required this.items,
    required this.top,
    required this.builder,
    this.left,
    super.key,
  });

  final String label;
  final List<MenuElement> items;
  final double top;
  final double? left;
  final Widget Function(BuildContext context, bool lit) builder;

  @override
  State<_MenuAnchor> createState() => _MenuAnchorState();
}

class _MenuAnchorState extends State<_MenuAnchor> {
  var _open = false;

  void _show() {
    final box = context.findRenderObject();
    if (box is! RenderBox) return;
    final left = widget.left;
    setState(() => _open = true);
    showMenu(
      context,
      anchor:
          box.localToGlobal(Offset(left ?? box.size.width, widget.top)) &
          Size.zero,
      placement: left == null
          ? PopoverPlacement.bottomEnd
          : PopoverPlacement.bottomStart,
      width: 208,
      look: MenuLook.raised,
      items: widget.items,
      onClosed: () {
        if (mounted) setState(() => _open = false);
      },
    );
  }

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: _show,
    semanticLabel: widget.label,
    builder: (context, state) =>
        widget.builder(context, _open || state.hovered),
  );
}

/// A coluna "Todos os agentes": as adicionadas à bancada, as globais e as de
/// fora, cada grupo com o seu jeito de tirar.
class _Everyone extends StatelessWidget {
  const _Everyone({required this.bench, required this.onAdd});

  final BenchSkills bench;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<SkillsCubit>();
    return _DropZone(
      hint: 'Soltar: para todos os agentes',
      accepts: (drag) => drag.from != null,
      onDrop: (drag) => unawaited(cubit.shareWithAll(drag.name)),
      color: c.carbon,
      border: EgeonColors.clear,
      padding: EdgeInsets.zero,
      child: ListView(
        key: const ValueKey('bench-everyone'),
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s3,
          vertical: EgeonSpace.s4,
        ),
        children: _spaced([
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: EgeonSpace.s05,
              children: [
                Text('Todos os agentes', style: _heading(context)),
                Text(
                  'Vale também para quem entrar depois',
                  style: libraryText(context),
                ),
              ],
            ),
          ),
          const _GroupTitle('Adicionadas aqui', top: EgeonSpace.s1),
          for (final name in bench.added)
            _row(
              context,
              name,
              sub: 'Só nesta bancada',
              draggable: true,
              trailing: SkillIconButton(
                key: ValueKey('bench-remove-$name'),
                icon: EgIcons.x,
                tooltip: 'Tirar de todos os agentes',
                removes: true,
                onPressed: () => unawaited(cubit.unlink(name)),
              ),
              remove: 'Tirar de todos os agentes',
              onRemove: () => unawaited(cubit.unlink(name)),
            ),
          Padding(
            padding: const EdgeInsets.only(top: EgeonSpace.s05),
            child: _AddSkill(onPressed: onAdd),
          ),
          const _GroupTitle('Globais', hint: 'Valem em todas as bancadas'),
          // Sem nenhuma, o grupo fica: é onde se descobre que elas existem.
          if (bench.globals.isEmpty)
            Padding(
              key: const ValueKey('bench-globals-empty'),
              padding: const EdgeInsets.symmetric(
                horizontal: 6,
                vertical: EgeonSpace.s1,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  const GlobalBadge(size: 18),
                  Expanded(
                    child: Text(
                      bench.board.library.any((s) => s.editable && s.global)
                          ? 'As suas globais já estão em "Adicionadas aqui".'
                          : 'Nenhuma ainda. Para ter uma, edite a skill na '
                                'biblioteca e marque "Global" em "Onde vale".',
                      style: libraryText(context),
                    ),
                  ),
                ],
              ),
            ),
          for (final name in bench.globals) _switchable(context, name),
          if (bench.installed.isNotEmpty)
            _OutsideGroup(
              key: const ValueKey('bench-installed'),
              bench: bench,
              source: SkillSource.imported,
              names: bench.installed,
              row: _switchable,
            ),
          if (bench.project.isNotEmpty)
            _OutsideGroup(
              key: const ValueKey('bench-project'),
              bench: bench,
              source: SkillSource.repo,
              names: bench.project,
              row: _switchable,
            ),
        ]),
      ),
    );
  }

  static const _gap = 6.0;

  static List<Widget> _spaced(List<Widget> parts) => [
    for (final (i, part) in parts.indexed)
      i == 0
          ? part
          : Padding(
              padding: const EdgeInsets.only(top: _gap),
              child: part,
            ),
  ];

  Widget _switchable(BuildContext context, String name) {
    final cubit = context.read<SkillsCubit>();
    final off = bench.offHere(name);
    final global = bench.globals.contains(name);
    void flip() => unawaited(cubit.toggle(name, on: off));
    return _row(
      context,
      name,
      sub: off ? 'Desligada nesta bancada' : 'Ligada',
      off: off,
      global: global,
      trailing: Tooltip(
        message: off ? 'Ligar na bancada' : 'Desligar na bancada',
        child: Toggle(
          key: ValueKey('bench-toggle-$name'),
          on: !off,
          onChanged: (_) => flip(),
        ),
      ),
      remove: off ? 'Ligar na bancada' : 'Desligar na bancada',
      onRemove: flip,
    );
  }

  Widget _row(
    BuildContext context,
    String name, {
    required String sub,
    required Widget trailing,
    required String remove,
    required VoidCallback onRemove,
    bool off = false,
    bool global = false,
    bool draggable = false,
  }) {
    final c = context.eg;
    final body = _MenuAnchor(
      label: name,
      left: 56,
      top: 48,
      items: [
        MenuItem(
          'Ver a skill',
          onSelected: () => openSkill(context, bench.board, name),
        ),
        MenuItem(remove, danger: !off, onSelected: onRemove),
      ],
      builder: (context, lit) => Container(
        padding: const EdgeInsets.fromLTRB(6, 5, 44, 5),
        decoration: BoxDecoration(
          color: lit ? EgeonColors.overlay6 : null,
          borderRadius: BorderRadius.circular(EgeonRadius.lg),
        ),
        child: Row(
          spacing: 10,
          children: [
            SkillItem(
              skillFigure(bench.board, name),
              size: 44,
              off: off,
              global: global,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: EgeonType.small.copyWith(
                      fontWeight: FontWeight.w600,
                      color: off ? c.textSecondary : c.textPrimary,
                      decoration: TextDecoration.none,
                    ),
                  ),
                  Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: libraryText(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    // O botão fica por cima, no respiro da direita: ele não é parte do clique
    // que abre o menu.
    return Stack(
      key: ValueKey('bench-all-$name'),
      alignment: Alignment.centerRight,
      children: [
        if (draggable)
          _BenchDraggable(board: bench.board, name: name, child: body)
        else
          body,
        Padding(
          padding: EdgeInsets.only(right: draggable ? 7 : 6),
          child: trailing,
        ),
      ],
    );
  }
}

/// As que o CLI carrega sozinho: fechadas, porque costumam ser dezenas que
/// ninguém escolheu aqui, com um interruptor para todas.
class _OutsideGroup extends StatefulWidget {
  const _OutsideGroup({
    required this.bench,
    required this.source,
    required this.names,
    required this.row,
    super.key,
  });

  final BenchSkills bench;
  final SkillSource source;
  final List<String> names;
  final Widget Function(BuildContext context, String name) row;

  @override
  State<_OutsideGroup> createState() => _OutsideGroupState();
}

class _OutsideGroupState extends State<_OutsideGroup> {
  var _open = false;
  var _saving = false;

  Future<void> _all(List<String> names, {required bool on}) async {
    setState(() => _saving = true);
    await context.read<SkillsCubit>().toggleAll(names, on: on);
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final names = widget.names;
    final on = [
      for (final name in names)
        if (!widget.bench.offHere(name)) name,
    ];
    final total = names.length;
    final summary =
        '$total ${total == 1 ? 'instalada' : 'instaladas'} · '
        '${on.length} ${on.length == 1 ? 'ligada' : 'ligadas'}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: _GroupTitle(
                widget.source.groupTitle,
                hint: widget.source.groupHint(widget.bench.board),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 14, right: 6),
              child: Tooltip(
                message:
                    '${on.isEmpty ? 'Ligar' : 'Desligar'} todas nesta bancada. '
                    'Vale quando reiniciar os terminais.',
                child: Toggle(
                  key: ValueKey('bench-toggle-all-${widget.source.name}'),
                  on: on.isNotEmpty,
                  onChanged: _saving
                      ? null
                      : (_) => unawaited(
                          on.isEmpty
                              ? _all(names, on: true)
                              : _all(on, on: false),
                        ),
                ),
              ),
            ),
          ],
        ),
        Semantics(
          expanded: _open,
          child: Pressable(
            key: ValueKey('bench-fold-${widget.source.name}'),
            onPressed: () => setState(() => _open = !_open),
            semanticLabel: summary,
            builder: (context, state) => Container(
              height: EgeonSize.row,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                color: state.hovered ? EgeonColors.overlay6 : null,
                borderRadius: BorderRadius.circular(EgeonRadius.md),
              ),
              child: Row(
                spacing: EgeonSpace.s2,
                children: [
                  EgIcon(
                    _open ? EgIcons.chevronDown : EgIcons.chevronRight,
                    size: EgIconSize.sm,
                    color: c.textSecondary,
                  ),
                  Expanded(
                    child: Text(
                      summary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: libraryText(
                        context,
                      ).copyWith(color: c.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open)
          for (final name in names) widget.row(context, name),
      ],
    );
  }
}

TextStyle _heading(BuildContext context) => EgeonType.label.copyWith(
  fontSize: 15,
  height: 20 / 15,
  fontWeight: FontWeight.w600,
  color: context.eg.textPrimary,
  decoration: TextDecoration.none,
);

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.title, {this.hint, this.top = 14});

  final String title;
  final double top;
  final String? hint;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SkillGroupLabel(title, padding: EdgeInsets.fromLTRB(6, top, 6, 0)),
      if (hint != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 6, 2),
          child: Text(hint!, style: libraryText(context)),
        ),
    ],
  );
}

/// "Adicionar skill", tracejado, no fim das adicionadas.
class _AddSkill extends StatelessWidget {
  const _AddSkill({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      key: const ValueKey('bench-add-everyone'),
      onPressed: onPressed,
      builder: (context, state) {
        final color = state.hovered ? c.accent : c.textSecondary;
        return SizedBox(
          height: EgeonSize.controlMd,
          child: Stack(
            fit: StackFit.expand,
            children: [
              DashedRing(
                color: state.hovered ? c.accent : EgeonColors.overlay14,
                radius: EgeonRadius.md,
                width: EgeonBorder.state,
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: EgeonSpace.s2,
                children: [
                  EgIcon(EgIcons.plus, size: EgIconSize.sm, color: color),
                  Text(
                    'Adicionar skill',
                    style: EgeonType.small.copyWith(
                      fontWeight: FontWeight.w500,
                      color: color,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Um agente com o equipamento dele e, no pé, o que recebe de todos.
class _AgentCard extends StatelessWidget {
  const _AgentCard({
    required this.bench,
    required this.node,
    required this.density,
    required this.width,
    required this.faces,
    required this.hovered,
    required this.onHover,
    required this.onAdd,
    super.key,
  });

  final BenchSkills bench;
  final NodeSkills node;
  final _Density density;
  final double width;
  final AgentFaces faces;
  final String? hovered;
  final ValueChanged<String?> onHover;
  final VoidCallback onAdd;

  bool get _compact => density == _Density.compact;

  /// Quatro por linha no quadro folgado; no compacto, quantos couberem.
  double get _slot {
    if (_compact) return density.item;
    const border = 2 * EgeonBorder.hairline;
    // A folga evita que o arredondamento jogue o quarto para a linha de baixo.
    return (width - border - density.padding.horizontal - 3 * 6) / 4 - 0.01;
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SkillsCubit>();
    final id = node.node;
    final own = bench.own(node);
    final inherited = bench.inherited(node);
    final installed = bench.inheritedInstalled(node);
    final off = inherited.where((s) => !s.on).length;
    return _DropZone(
      hint: 'Soltar: só para o $id',
      accepts: (drag) => drag.from != id,
      onDrop: (drag) => unawaited(switch (drag.from) {
        final from? => cubit.move(drag.name, from: from, to: id),
        null => cubit.keepOnly(drag.name, id),
      }),
      color: null,
      border: EgeonColors.overlay8,
      padding: density.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            spacing: EgeonSpace.s3,
            children: [
              faces.portrait(context, id, 40),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _heading(context),
                    ),
                    DefaultTextStyle(
                      style: libraryText(context),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      child: node.delivery == SkillDelivery.none
                          ? const Text('Comando próprio: não recebe skills')
                          : faces.role?.call(id) ?? const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              if (_compact) Text('${own.length}', style: libraryText(context)),
            ],
          ),
          Expanded(
            child: Wrap(
              spacing: _compact ? 7 : 6,
              runSpacing: _compact ? EgeonSpace.s2 : 6,
              children: [
                for (final (i, name) in own.indexed)
                  SizedBox(
                    width: _slot,
                    child: _own(
                      context,
                      name,
                      last: _compact ? i % 5 > 2 : i % 4 > 1,
                    ),
                  ),
                SizedBox(width: _slot, child: _add(context)),
              ],
            ),
          ),
          if (inherited.isNotEmpty)
            Container(
              padding: const EdgeInsets.only(top: 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: EgeonColors.overlay6)),
              ),
              child: Row(
                children: [
                  Text('De todos', style: libraryText(context)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final s in inherited)
                          if (!installed.contains(s))
                            _inherited(context, s.name, on: s.on),
                        if (installed.isNotEmpty)
                          InstalledSkillsPill(
                            key: ValueKey('bench-installed-$id'),
                            node: id,
                            skills: installed,
                            height: density.inherited,
                            wait: installed
                                .map((s) => bench.waiting(node, s.name))
                                .nonNulls
                                .firstOrNull,
                          ),
                      ],
                    ),
                  ),
                  if (!_compact && off > 0)
                    Text(
                      off == 1 ? '1 desligada' : '$off desligadas',
                      style: libraryText(context),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// [last]: no fim da linha, o menu abre para a esquerda.
  Widget _own(BuildContext context, String name, {required bool last}) {
    final cubit = context.read<SkillsCubit>();
    final wait = bench.waiting(node, name);
    final description = bench.board.skill(name)?.description ?? '';
    final twin = _compact && hovered == name;
    return MouseRegion(
      onEnter: _compact ? (_) => onHover(name) : null,
      onExit: _compact ? (_) => onHover(null) : null,
      child: _BenchDraggable(
        board: bench.board,
        name: name,
        from: node.node,
        child: Tooltip(
          instant: _compact,
          message: [
            if (_compact || description.isEmpty) name else description,
            ?wait?.label,
          ].join(' · '),
          child: _MenuAnchor(
            key: ValueKey('bench-own-${node.node}-$name'),
            label: name,
            left: last ? null : 0,
            top: _compact ? 46 : 72,
            items: [
              MenuItem(
                'Ver a skill',
                onSelected: () => openSkill(context, bench.board, name),
              ),
              MenuItem(
                'Passar para todos os agentes',
                onSelected: () => unawaited(cubit.shareWithAll(name)),
              ),
              MenuItem(
                'Tirar do ${node.node}',
                danger: true,
                onSelected: () =>
                    unawaited(cubit.unlink(name, node: node.node)),
              ),
            ],
            builder: (context, lit) => _Slot(
              compact: _compact,
              hovered: lit,
              ringed: twin,
              label: name,
              color: EgeonColors.soft,
              child: _Waiting(
                wait,
                wide: !_compact,
                key: ValueKey('bench-wait-${node.node}-$name'),
                child: SkillItem(
                  skillFigure(bench.board, name),
                  size: density.item,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _add(BuildContext context) {
    final c = context.eg;
    return Tooltip(
      message: 'Adicionar skill ao ${node.node}',
      child: Pressable(
        key: ValueKey('bench-add-${node.node}'),
        onPressed: onAdd,
        semanticLabel: 'Adicionar skill ao ${node.node}',
        builder: (context, state) => _Slot(
          compact: _compact,
          hovered: false,
          label: 'Adicionar',
          color: c.textSecondary,
          child: SkillAddSlot(size: density.item, hovered: state.hovered),
        ),
      ),
    );
  }

  Widget _inherited(BuildContext context, String name, {required bool on}) {
    final id = node.node;
    final global = bench.globals.contains(name);
    final wait = bench.waiting(node, name);
    final label = [
      '$name${global ? ' (global)' : ''}: '
          '${on ? 'desligar no' : 'ligar no'} $id',
      ?wait?.label,
    ].join(' · ');
    return Tooltip(
      message: label,
      child: Semantics(
        toggled: on,
        child: Pressable(
          key: ValueKey('bench-inherited-$id-$name'),
          semanticLabel: label,
          onPressed: () => unawaited(
            context.read<SkillsCubit>().toggle(name, on: !on, node: id),
          ),
          builder: (context, state) => DecoratedBox(
            decoration: BoxDecoration(
              color: state.hovered ? EgeonColors.overlay8 : null,
              borderRadius: BorderRadius.circular(9),
            ),
            child: _Waiting(
              wait,
              key: ValueKey('bench-wait-$id-$name'),
              child: SkillItem(
                skillFigure(bench.board, name),
                size: density.inherited,
                off: !on,
                global: global,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// O lugar de um item no agente: o nome embaixo só no quadro folgado.
class _Slot extends StatelessWidget {
  const _Slot({
    required this.compact,
    required this.hovered,
    required this.label,
    required this.color,
    required this.child,
    this.ringed = false,
  });

  final bool compact;
  final bool hovered;
  final bool ringed;
  final String label;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (compact) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(SkillItem.radiusOf(40)),
          boxShadow: ringed
              ? [BoxShadow(color: context.eg.accent, spreadRadius: 2)]
              : null,
          color: ringed ? context.eg.graphite : null,
        ),
        child: child,
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
      decoration: BoxDecoration(
        color: hovered ? EgeonColors.overlay6 : null,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          child,
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: libraryMeta(context).copyWith(height: 14 / 11, color: color),
          ),
        ],
      ),
    );
  }
}

/// O ponto de "ainda não chegou ao agente" no canto do item.
class _Waiting extends StatelessWidget {
  const _Waiting(
    this.wait, {
    required this.child,
    this.wide = false,
    super.key,
  });

  /// No item grande o ponto sai um pouco mais.
  final bool wide;

  final SkillWait? wait;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final wait = this.wait;
    if (wait == null) return child;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        Positioned(
          right: wide ? -4 : -3,
          top: -3,
          child: SkillWaitDot(wait, ring: context.eg.graphite),
        ),
      ],
    );
  }
}

/// O que os pontos e o globo dizem.
class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    Widget entry(Widget mark, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        mark,
        Text(text, style: libraryText(context)),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s6,
        vertical: EgeonSpace.s3,
      ),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: EgeonColors.overlay6)),
      ),
      child: Row(
        spacing: EgeonSpace.s5,
        children: [
          for (final wait in SkillWait.values)
            entry(SkillWaitDot(wait), wait.label),
          const Spacer(),
          entry(
            const GlobalBadge(size: 16, ringed: false),
            'Global: vale em todas as bancadas',
          ),
        ],
      ),
    );
  }
}
