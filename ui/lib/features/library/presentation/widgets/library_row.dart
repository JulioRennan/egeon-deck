import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/dashed_ring.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';

/// A linha de um item salvo: a figura à esquerda, os textos e o ⋯ que aparece
/// com o ponteiro em cima. O botão direito abre o mesmo menu, onde clicou.
class LibraryRow extends StatefulWidget {
  const LibraryRow({
    required this.name,
    required this.figure,
    required this.details,
    required this.menu,
    this.fresh = false,
    super.key,
  });

  final String name;
  final Widget figure;

  /// As linhas embaixo do nome.
  final List<Widget> details;
  final List<MenuElement> menu;

  /// Acabou de ser salvo: fica em destaque.
  final bool fresh;

  static const _gap = 12.0;
  static const _side = 10.0;

  /// Onde o texto começa, com uma figura de [figure] de largura.
  static double textStart(double figure) => _side + figure + _gap;

  @override
  State<LibraryRow> createState() => _LibraryRowState();
}

class _LibraryRowState extends State<LibraryRow> {
  final _more = GlobalKey();
  var _hovered = false;
  var _menuOpen = false;

  void _open(Rect anchor) {
    setState(() => _menuOpen = true);
    showMenu(
      context,
      anchor: anchor,
      items: widget.menu,
      width: 210,
      onClosed: () {
        if (mounted) setState(() => _menuOpen = false);
      },
    );
  }

  void _openFromButton() {
    final box = _more.currentContext?.findRenderObject() as RenderBox?;
    if (box != null) _open(box.localToGlobal(Offset.zero) & box.size);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final hot = _hovered || _menuOpen;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapUp: (d) => _open(d.globalPosition & Size.zero),
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(
            horizontal: LibraryRow._side,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: widget.fresh
                ? c.accent.withValues(alpha: 0.08)
                : _menuOpen
                ? EgeonColors.overlay8
                : hot
                ? EgeonColors.overlay4
                : null,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
            border: Border.all(
              color: widget.fresh
                  ? c.accent.withValues(alpha: 0.3)
                  : EgeonColors.clear,
            ),
          ),
          child: Row(
            children: [
              widget.figure,
              const SizedBox(width: LibraryRow._gap),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.label.copyWith(
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                    ...widget.details,
                    if (widget.fresh)
                      Text(
                        'acabou de salvar',
                        style: libraryMeta(context).copyWith(color: c.accent),
                      ),
                  ],
                ),
              ),
              KeyedSubtree(
                key: _more,
                child: Opacity(
                  opacity: hot ? 1 : 0,
                  child: IgnorePointer(
                    ignoring: !hot,
                    child: IconButton(
                      icon: EgIcons.more,
                      tooltip: 'Mais ações',
                      compact: true,
                      onPressed: _openFromButton,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A linha miúda de um item.
TextStyle libraryMeta(BuildContext context) => EgeonType.caption.copyWith(
  fontSize: 11,
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  color: context.eg.textMuted,
  decoration: TextDecoration.none,
);

/// A descrição de um item, numa linha.
TextStyle libraryText(BuildContext context) => EgeonType.caption.copyWith(
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
  color: context.eg.textSecondary,
  decoration: TextDecoration.none,
);

/// O lugar de um item que está no ar: ele esmaecido, com o contorno.
class LibraryDragSlot extends StatelessWidget {
  const LibraryDragSlot({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Opacity(opacity: 0.45, child: child),
      Positioned.fill(
        child: DashedRing(
          color: context.eg.accent.withValues(alpha: 0.5),
          radius: EgeonRadius.lg,
        ),
      ),
    ],
  );
}
