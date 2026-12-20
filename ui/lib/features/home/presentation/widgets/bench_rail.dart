import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/widgets.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/eg/attention_ring.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/hourglass.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/tool_button.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../core/domain/entities/activity_summary.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../tabs/domain/entities/workbench_tab.dart';
import 'drawer_hover.dart';

/// O trilho de bancadas à esquerda: duas pastilhas de vidro, uma com "Nova
/// bancada" e outra com "Todas as bancadas" (abre a gaveta, com o total de
/// pedidos que esperam você) e uma tecla por bancada aberta. Cada tecla traz
/// as iniciais na cor da bancada, o fundo tingido e o traço de 2px na atual e
/// o estado de quem trabalha, terminou ou espera você.
/// As bancadas: dois cartões empilhados, com o ponto de cada uma, como as
/// linhas da barra lateral que o botão abre.
const benchesIcon = EgIconData('benches', [
  EgRect(2, 2.5, 12, 4.5, 1.5),
  EgRect(2, 9, 12, 4.5, 1.5),
  EgPath('M4.75 4.75h.01M4.75 11.25h.01M7 4.75h4.5M7 11.25h4.5'),
]);

class BenchRail extends StatelessWidget {
  const BenchRail({
    required this.tabs,
    required this.drawerOpen,
    required this.onPick,
    required this.onNew,
    required this.onToggleDrawer,
    this.onClose,
    this.onReorder,
    this.drawerHover,
    this.inset = left,
    this.slots = const {},
    this.skills,
    super.key,
  });

  /// As bancadas na janela dividida e o número da divisão de cada uma
  /// (decisão 102): sobem para o topo, nessa ordem, com o número no canto.
  final Map<String, int> slots;

  /// O botão das skills, abaixo do +: quem compõe a casca o monta.
  final Widget? skills;

  /// A distância da borda esquerda até as teclas: 24 fora da moldura (chat), 12
  /// dentro do canvas.
  final double inset;

  final List<WorkbenchTab> tabs;
  final bool drawerOpen;
  final ValueChanged<String> onPick;
  final VoidCallback onNew;
  final VoidCallback onToggleDrawer;

  /// "Fechar bancada" no menu do botão direito (a bancada segue rodando).
  final ValueChanged<String>? onClose;

  /// Soltar uma tecla noutro lugar: a nova ordem, só com os ids.
  final ValueChanged<List<String>>? onReorder;

  /// Passar o mouse no botão da gaveta a abre.
  final DrawerHover? drawerHover;

  /// A coluna do trilho: 4 de respiro e uma tecla de 36.
  static const width = 44.0;
  static const left = 24.0;

  static String initials(String name) => benchInitials(name);

  /// Quantos pedidos esperam você, somando as bancadas.
  int get _attention => tabs.fold(0, (sum, t) => sum + t.summary.attention);

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    // A faixa inteira à esquerda da moldura, da borda da janela até ela e de
    // cima a baixo, abre a gaveta com o mouse.
    return DrawerHoverRegion(
      hover: drawerHover,
      opens: true,
      child: Padding(
        padding: EdgeInsets.only(left: inset),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GlassSurface(
                  padding: const EdgeInsets.all(EgeonSpace.s1),
                  child: ToolButton(
                    icon: EgIcons.plus,
                    tooltip: 'Nova bancada',
                    onPressed: onNew,
                  ),
                ),
                if (skills case final skills?) ...[
                  const SizedBox(height: EgeonSpace.s3),
                  GlassSurface(
                    padding: const EdgeInsets.all(EgeonSpace.s1),
                    child: skills,
                  ),
                ],
                const SizedBox(height: EgeonSpace.s3),
                Flexible(
                  child: GlassSurface(
                    padding: const EdgeInsets.all(EgeonSpace.s1),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ToolButton(
                              icon: benchesIcon,
                              tooltip: 'Todas as bancadas',
                              shortcut: appShortcutLabel('/'),
                              selected: drawerOpen,
                              onPressed: onToggleDrawer,
                            ),
                            if (_attention > 0)
                              Positioned(
                                right: 1,
                                top: 1,
                                child: IgnorePointer(
                                  child: AttentionRing(
                                    round: true,
                                    ring: false,
                                    child: _NeedsCount(_attention),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: EgeonSpace.s1,
                          ),
                          child: SizedBox(
                            width: 20,
                            height: 1,
                            child: ColoredBox(color: c.line),
                          ),
                        ),
                        Flexible(
                          child: SingleChildScrollView(
                            child: _RailList(
                              tabs: tabs,
                              slots: slots,
                              onPick: onPick,
                              onClose: onClose,
                              onReorder: onReorder,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// As teclas das bancadas, na ordem do core. Arrastar uma na vertical a muda de
/// lugar (a ordem nova só vai ao core ao soltar) e o botão direito abre o menu
/// com "Fechar bancada".
class _RailList extends StatefulWidget {
  const _RailList({
    required this.tabs,
    required this.slots,
    required this.onPick,
    required this.onClose,
    required this.onReorder,
  });

  final List<WorkbenchTab> tabs;
  final Map<String, int> slots;
  final ValueChanged<String> onPick;
  final ValueChanged<String>? onClose;
  final ValueChanged<List<String>>? onReorder;

  @override
  State<_RailList> createState() => _RailListState();
}

class _RailListState extends State<_RailList> {
  static const _pitch = EgeonSize.controlMd + EgeonSpace.s1;

  List<String>? _order;
  String? _dragging;
  double _dy = 0;
  int _from = 0;

  List<String> get _ids => _order ?? [for (final t in widget.tabs) t.id];

  void _start(String id) {
    final ids = _ids;
    setState(() {
      _order = [...ids];
      _dragging = id;
      _dy = 0;
      _from = ids.indexOf(id);
    });
  }

  void _update(double delta) {
    final id = _dragging;
    final order = _order;
    if (id == null || order == null) return;
    _dy += delta;
    final target = (_from + (_dy / _pitch).round()).clamp(0, order.length - 1);
    setState(() {
      if (order.indexOf(id) != target) {
        order
          ..remove(id)
          ..insert(target, id);
      }
    });
  }

  void _end() {
    final order = _order;
    final changed =
        order != null &&
        !_sameOrder(order, [for (final t in widget.tabs) t.id]);
    setState(() {
      _order = null;
      _dragging = null;
      _dy = 0;
    });
    if (changed) widget.onReorder?.call(order);
  }

  static bool _sameOrder(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final byId = {for (final t in widget.tabs) t.id: t};
    final slots = widget.slots;
    final split = [
      for (final e
          in (slots.entries.toList()
            ..sort((a, b) => a.value.compareTo(b.value))))
        if (byId.containsKey(e.key)) e.key,
    ];
    final ids = [
      for (final id in _ids)
        if (byId.containsKey(id) && !slots.containsKey(id)) id,
    ];
    final c = context.eg;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // As da janela dividida no topo, na ordem das divisões.
        for (final id in split) ...[
          _draggable(
            byId[id]!,
            RailBench(
              key: ValueKey('rail-${byId[id]!.id}'),
              tab: byId[id]!,
              slot: slots[id],
              onPressed: () => widget.onPick(id),
            ),
          ),
          const SizedBox(height: EgeonSpace.s1),
        ],
        if (split.isNotEmpty && ids.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: EgeonSpace.s1),
            child: SizedBox(
              width: 20,
              height: 1,
              child: ColoredBox(color: c.line),
            ),
          ),
        for (final id in ids) ...[
          _tile(context, byId[id]!, ids.indexOf(id)),
          if (id != ids.last) const SizedBox(height: EgeonSpace.s1),
        ],
      ],
    );
  }

  Widget _tile(BuildContext context, WorkbenchTab tab, int index) {
    final dragging = _dragging == tab.id;
    // A tecla arrastada segue o dedo: o quanto ela já andou menos o que o
    // lugar novo já cobre.
    final shift = dragging ? _dy - (index - _from) * _pitch : 0.0;
    return Transform.translate(
      key: ValueKey('rail-${tab.id}'),
      offset: Offset(0, shift),
      child: GestureDetector(
        // O arrasto conta desde o toque: a folga de 18px não some do caminho.
        dragStartBehavior: DragStartBehavior.down,
        onVerticalDragStart: widget.onReorder == null
            ? null
            : (_) => _start(tab.id),
        onVerticalDragUpdate: widget.onReorder == null
            ? null
            : (d) => _update(d.delta.dy),
        onVerticalDragEnd: widget.onReorder == null ? null : (_) => _end(),
        onVerticalDragCancel: widget.onReorder == null ? null : _end,
        child: _draggable(
          tab,
          RailBench(
            tab: tab,
            onPressed: () => widget.onPick(tab.id),
            onClose: widget.onClose == null
                ? null
                : () => widget.onClose!(tab.id),
          ),
        ),
      ),
    );
  }

  /// Arrastar a tecla para o lado e soltar numa divisão abre a bancada lá
  /// (decisão 102); na vertical, o arrasto continua sendo o de reordenar.
  Widget _draggable(WorkbenchTab tab, Widget child) => Draggable<WorkbenchTab>(
    data: tab,
    affinity: Axis.horizontal,
    feedback: RailBench(tab: tab, onPressed: () {}),
    childWhenDragging: Opacity(opacity: 0.4, child: child),
    child: child,
  );
}

/// Uma bancada no trilho. O canto mostra o primeiro dos estados que a barra
/// aberta escreve (pedido, terminou, trabalho, segundo plano), e a dica os
/// traz todos, com o mesmo texto.
class RailBench extends StatelessWidget {
  const RailBench({
    required this.tab,
    required this.onPressed,
    this.onClose,
    this.slot,
    super.key,
  });

  final WorkbenchTab tab;

  /// O número da divisão em que ela está na janela dividida.
  final int? slot;
  final VoidCallback onPressed;

  /// Ligado, o botão direito abre o menu "Fechar bancada".
  final VoidCallback? onClose;

  /// O estado do canto; nulo é bancada parada.
  BenchState? get badge => tab.summary.states.firstOrNull;

  /// "2 esperando você · 1 em trabalho", ou "parada".
  String get status {
    final s = tab.summary;
    final states = s.states;
    return states.isEmpty ? 'parada' : states.map(s.label).join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final color = BenchIdentity.of(tab.color).color(c);
    final label = '${tab.name} · $status';
    return Tooltip(
      message: label,
      child: Pressable(
        onPressed: onPressed,
        onSecondaryPressed: onClose == null
            ? null
            : () {
                final box = context.findRenderObject()! as RenderBox;
                showMenu(
                  context,
                  anchor:
                      Offset(
                        box.localToGlobal(Offset.zero).dx + box.size.width + 6,
                        box.localToGlobal(Offset.zero).dy,
                      ) &
                      Size.zero,
                  items: [
                    MenuItem(
                      'Fechar bancada',
                      icon: EgIcons.x,
                      shortcut: appShortcutLabel('W'),
                      onSelected: onClose,
                    ),
                  ],
                );
              },
        semanticLabel: label,
        builder: (context, s) => Stack(
          clipBehavior: Clip.none,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: tab.isActive
                    ? color.withValues(alpha: 0.14)
                    : (s.hovered ? c.steel : EgeonColors.overlay4),
                borderRadius: BorderRadius.circular(EgeonRadius.md),
                border: s.focused
                    ? Border.all(color: c.accent, width: EgeonBorder.focus)
                    : null,
              ),
              child: SizedBox(
                width: EgeonSize.controlMd,
                height: EgeonSize.controlMd,
                child: Center(
                  child: Text(
                    BenchRail.initials(tab.name),
                    style: EgeonType.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0,
                      height: 1,
                      color: color,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
            if (tab.isActive)
              Positioned(
                left: -4,
                top: 6,
                bottom: 6,
                width: 2,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            if (badge case final badge?)
              Positioned(right: -2, top: -2, child: _BadgeDot(badge)),
            if (slot case final slot?)
              Positioned(
                right: 2,
                bottom: 1,
                child: Text(
                  '$slot',
                  key: ValueKey('rail-slot-$slot'),
                  style: EgeonType.monoMeta.copyWith(
                    fontSize: 9,
                    height: 1,
                    color: c.textMuted,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// O selo de pedidos no botão da gaveta (a v3): pílula laranja de 15, mono 10
/// w600 em `onAttention`.
class _NeedsCount extends StatelessWidget {
  const _NeedsCount(this.count);

  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Semantics(
      label: '$count esperando você',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.attention,
          borderRadius: BorderRadius.circular(EgeonRadius.full),
        ),
        child: SizedBox(
          height: 15,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 15),
            child: Center(
              widthFactor: 1,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '$count',
                  style: EgeonType.monoMeta.copyWith(
                    color: c.onAttention,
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
      ),
    );
  }
}

class _BadgeDot extends StatelessWidget {
  const _BadgeDot(this.badge);

  final BenchState badge;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget dot(Color color) => DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        // O anel de 2px na cor da pastilha recorta o ponto da tecla.
        boxShadow: [BoxShadow(color: c.graphite, spreadRadius: 2)],
      ),
      child: const SizedBox(width: 8, height: 8),
    );
    Widget onPill(Widget child) => DecoratedBox(
      decoration: BoxDecoration(color: c.graphite, shape: BoxShape.circle),
      child: Padding(padding: const EdgeInsets.all(1), child: child),
    );
    return switch (badge) {
      BenchState.attention => AttentionRing(
        round: true,
        ring: false,
        child: dot(c.attention),
      ),
      // O "terminou" pulsa como o `.pulse-g` da v3: o mesmo halo do "precisa
      // de você", em verde.
      BenchState.done => AttentionRing(
        round: true,
        ring: false,
        color: c.success,
        child: dot(c.success),
      ),
      BenchState.preparing ||
      BenchState.working => onPill(const Spinner(size: 10)),
      BenchState.background => onPill(const Hourglass(size: 10)),
    };
  }
}
