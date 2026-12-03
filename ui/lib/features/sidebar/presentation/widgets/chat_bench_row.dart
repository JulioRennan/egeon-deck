import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/bench_conversation_scope.dart';
import '../../../../commons/utils/bench_identity.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/motion.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/press_drag.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/sidebar_bench.dart';
import 'bench_cost_label.dart';
import 'drag_hooks.dart';
import 'sidebar_item.dart';

/// A bancada na coluna do chat (v4): a seta que abre, o quadradinho com as
/// iniciais na cor dela, o nome, o custo e, embaixo, o estado com os sinais da
/// barra lateral. Aberta, as conversas dela logo abaixo, presas a um fio na
/// cor dela. Só a bancada na tela tem conversas a mostrar: nas outras, a seta
/// troca de bancada, como o clique.
class ChatBenchRow extends StatefulWidget {
  const ChatBenchRow({
    required this.bench,
    required this.onPressed,
    required this.onMenu,
    this.conversations,
    this.showOrigin = false,
    this.drag,
    super.key,
  });

  final SidebarBench bench;
  final VoidCallback onPressed;
  final ItemMenu onMenu;

  /// As conversas desta bancada; só a da tela as tem.
  final Widget? conversations;

  /// Na visão Ativas, o projeto depois do estado.
  final bool showOrigin;
  final DragHooks? drag;

  /// O quadradinho das iniciais.
  static const tile = 32.0;

  @override
  State<ChatBenchRow> createState() => _ChatBenchRowState();
}

class _ChatBenchRowState extends State<ChatBenchRow> {
  /// Recolhida à mão; nasce aberta.
  bool _folded = false;

  /// Até duas iniciais, das duas primeiras palavras do nome.
  static String _initials(String name) {
    final words = name
        .split(RegExp(r'[\s\-_/.]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final bench = widget.bench;
    final color = BenchIdentity.of(bench.color).color(c);
    final current = bench.selected;
    // No chat a bancada na tela é a conversa geral: o clique a abre, e a linha
    // fica marcada enquanto ela está aberta.
    final scope = current ? BenchConversationScope.maybeOf(context) : null;
    final onClick = scope?.openBench ?? widget.onPressed;
    final marked = scope?.benchOpen ?? false;
    final canOpen = current || bench.live;
    final open = widget.conversations != null && !_folded;
    final drag = widget.drag;
    final row = DecoratedBox(
      decoration: BoxDecoration(
        color: marked
            ? color.withValues(alpha: 0.16)
            : current
            ? color.withValues(alpha: 0.07)
            : null,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: EgeonSpace.s05),
        child: Row(
          children: [
            if (canOpen)
              _Twist(
                key: ValueKey('bench-twist-${bench.id}'),
                open: open,
                label: open
                    ? 'Recolher ${bench.name}'
                    : 'Mostrar conversas de ${bench.name}',
                onPressed: widget.conversations == null
                    ? widget.onPressed
                    : () => setState(() => _folded = !_folded),
              )
            else
              const SizedBox(width: 20),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onSecondaryTapUp: (d) => widget.onMenu(
                  Rect.fromLTWH(d.globalPosition.dx, d.globalPosition.dy, 0, 0),
                ),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: PressDrag(
                    onClick: onClick,
                    onBegin: drag == null
                        ? null
                        : (p) => drag.onBegin(drag.item, p),
                    onMove: drag?.onMove,
                    onEnd: drag == null
                        ? null
                        : (cancelled) => drag.onEnd(cancelled: cancelled),
                    child: Semantics(
                      button: true,
                      label: bench.name,
                      child: _body(c, color, current),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Opacity(
      opacity: (drag?.dimmed ?? false) || !canOpen ? 0.6 : 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          row,
          if (open)
            Container(
              key: ValueKey('bench-conversations-${bench.id}'),
              margin: const EdgeInsets.fromLTRB(39, 4, 0, 10),
              padding: const EdgeInsets.only(left: EgeonSpace.s2),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: color.withValues(alpha: current ? 0.4 : 0.2),
                    width: 2,
                  ),
                ),
              ),
              child: widget.conversations,
            ),
        ],
      ),
    );
  }

  Widget _body(EgeonColors c, Color color, bool current) {
    final bench = widget.bench;
    return Padding(
      padding: const EdgeInsets.fromLTRB(EgeonSpace.s2, 10, EgeonSpace.s3, 10),
      child: Row(
        children: [
          Container(
            width: ChatBenchRow.tile,
            height: ChatBenchRow.tile,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              // Redonda como os avatares das conversas: a bancada é a geral.
              shape: BoxShape.circle,
              border: current
                  ? Border.all(color: color.withValues(alpha: 0.4))
                  : null,
            ),
            child: Text(
              _initials(bench.name),
              key: ValueKey('bench-initials-${bench.id}'),
              style: EgeonType.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: color,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        bench.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: EgeonType.label.copyWith(
                          fontWeight: FontWeight.w600,
                          color: bench.removing ? c.textDisabled : color,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    BenchCostLabel(workbenchId: bench.id),
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Flexible(
                      child: BenchStatusLine(bench: bench, showCost: false),
                    ),
                    if (widget.showOrigin && bench.project != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          '· ${bench.project}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: EgeonType.caption.copyWith(
                            color: c.textDisabled,
                            decoration: TextDecoration.none,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A seta de abrir (`.tw`): 20 de largura, a altura da linha, em
/// `textDisabled`; no hover, `textPrimary` sobre o `overlay2`.
class _Twist extends StatelessWidget {
  const _Twist({
    required this.open,
    required this.label,
    required this.onPressed,
    super.key,
  });

  final bool open;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: label,
    builder: (context, s) => Container(
      width: 20,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: s.hovered ? EgeonColors.overlay2 : null,
        borderRadius: BorderRadius.circular(EgeonRadius.sm),
      ),
      child: AnimatedRotation(
        turns: open ? 0.25 : 0,
        duration: egDuration(context, EgeonMotion.fast),
        child: EgIcon(
          EgIcons.chevronRight,
          size: 12,
          color: s.hovered ? context.eg.textPrimary : context.eg.textDisabled,
        ),
      ),
    ),
  );
}
