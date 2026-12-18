import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/file_type_icon.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import '../cubit/files_cubit.dart';

/// Uma aba no ar: [tab] (o caminho, a `preview:` ou a URL) e o grupo [from]
/// de onde saiu; nulo, um arquivo arrastado da árvore.
class EditorTabDrag {
  const EditorTabDrag(this.tab, {this.from});

  final String tab;
  final int? from;
}

/// O ícone de uma aba: o do tipo do arquivo, o olho da prévia ou o globo da
/// web.
class EditorTabIcon extends StatelessWidget {
  const EditorTabIcon(this.tab, {super.key});

  final String tab;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return switch (EditorTab.of(tab)) {
      FileTab(:final path) => FileTypeIcon(path),
      PreviewTab() => EgIcon(
        EgIcons.eye,
        size: EgeonEditorSize.iconXs + 2,
        color: c.textSecondary,
      ),
      WebTab() => EgIcon(
        EgIcons.globe,
        size: EgeonEditorSize.iconXs + 2,
        color: c.textSecondary,
      ),
    };
  }
}

/// O que se arrasta para o editor (a aba, a linha da árvore): a etiqueta em
/// vidro com o ícone e o nome segue o ponteiro.
class EditorTabDraggable extends StatelessWidget {
  const EditorTabDraggable({
    required this.drag,
    required this.child,
    super.key,
  });

  final EditorTabDrag drag;
  final Widget child;

  @override
  Widget build(BuildContext context) => Draggable<EditorTabDrag>(
    data: drag,
    // O alvo lê o ponto da etiqueta: com a âncora no ponteiro, é o dele.
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: _DragLabel(drag.tab),
    childWhenDragging: Opacity(opacity: 0.4, child: child),
    child: child,
  );
}

class _DragLabel extends StatelessWidget {
  const _DragLabel(this.tab);

  final String tab;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Transform.translate(
      offset: const Offset(EgeonSpace.s3, EgeonSpace.s2),
      child: GlassSurface(
        key: const ValueKey('tab-drag-label'),
        radius: EgeonRadius.md,
        padding: const EdgeInsets.symmetric(
          horizontal: EgeonSpace.s3,
          vertical: EgeonSpace.s2,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: EgeonSpace.s2,
          children: [
            EditorTabIcon(tab),
            Text(
              EditorTab.of(tab).title,
              style: EgeonType.small.copyWith(
                color: c.textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Uma ponta do grupo (no eixo da divisão) ou o meio dele.
enum DropSide { before, center, after }

/// O corpo de um grupo como alvo da aba arrastada: o terço de cada ponta
/// divide (ou vai ao grupo daquele lado), o meio move para este grupo. O tom
/// mostra a metade ou o grupo inteiro onde ela vai cair, e o ponteiro é a mão
/// fechada (ADR-048).
class GroupDropZone extends StatefulWidget {
  const GroupDropZone({
    required this.index,
    required this.axis,
    required this.child,
    super.key,
  });

  final int index;

  /// Como os grupos se dividem: lado a lado na tela inteira, empilhados ao
  /// lado do canvas e do chat.
  final Axis axis;
  final Widget child;

  @override
  State<GroupDropZone> createState() => _GroupDropZoneState();
}

class _GroupDropZoneState extends State<GroupDropZone> {
  DropSide? _side;

  DropSide _sideAt(Offset global) {
    final box = context.findRenderObject()! as RenderBox;
    final local = box.globalToLocal(global);
    final at = widget.axis == Axis.horizontal
        ? local.dx / box.size.width
        : local.dy / box.size.height;
    if (at < EgeonEditorSize.dropEdge) return DropSide.before;
    if (at > 1 - EgeonEditorSize.dropEdge) return DropSide.after;
    return DropSide.center;
  }

  /// O lado que vale: a ponta sem grupo vizinho e sem divisão possível (já
  /// há dois, ou a aba é a única do grupo de onde vem) é o meio.
  DropSide _effective(DropSide side, EditorTabDrag drag) {
    if (side == DropSide.center) return side;
    final groups = context.read<FilesCubit>().layout.groups;
    if (groups.length == 1) {
      final alone = drag.from != null && groups.single.tabs.length < 2;
      return alone ? DropSide.center : side;
    }
    final neighbor = side == DropSide.before
        ? widget.index - 1
        : widget.index + 1;
    return neighbor >= 0 && neighbor < groups.length ? side : DropSide.center;
  }

  void _drop(EditorTabDrag drag, DropSide side) {
    final files = context.read<FilesCubit>();
    switch (side) {
      case DropSide.center:
        files.dropTab(drag.tab, from: drag.from, group: widget.index);
      case _ when files.layout.groups.length == 1:
        files.splitWith(
          drag.tab,
          from: drag.from,
          after: side == DropSide.after,
        );
      case DropSide.before:
        files.dropTab(drag.tab, from: drag.from, group: widget.index - 1);
      case DropSide.after:
        files.dropTab(drag.tab, from: drag.from, group: widget.index + 1);
    }
  }

  void _show(DropSide? side) {
    if (side != _side) setState(() => _side = side);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return DragTarget<EditorTabDrag>(
      onWillAcceptWithDetails: (_) => true,
      onMove: (d) => _show(_effective(_sideAt(d.offset), d.data)),
      onLeave: (_) => _show(null),
      onAcceptWithDetails: (d) {
        final side = _effective(_sideAt(d.offset), d.data);
        _show(null);
        _drop(d.data, side);
      },
      builder: (context, candidates, _) {
        final side = candidates.isEmpty ? null : _side;
        final horizontal = widget.axis == Axis.horizontal;
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            if (side != null) ...[
              const EditorDragCursor(),
              IgnorePointer(
                child: Align(
                  alignment: switch ((side, horizontal)) {
                    (DropSide.before, true) => Alignment.centerLeft,
                    (DropSide.before, false) => Alignment.topCenter,
                    (DropSide.after, true) => Alignment.centerRight,
                    (DropSide.after, false) => Alignment.bottomCenter,
                    (DropSide.center, _) => Alignment.center,
                  },
                  child: FractionallySizedBox(
                    widthFactor: side != DropSide.center && horizontal
                        ? 0.5
                        : 1,
                    heightFactor: side != DropSide.center && !horizontal
                        ? 0.5
                        : 1,
                    child: Container(
                      key: ValueKey('drop-zone-${side.name}'),
                      decoration: BoxDecoration(
                        color: c.dropZone,
                        border: Border.all(color: c.dropZoneLine),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// A camada da mão fechada por cima do alvo enquanto a aba passa por ele: o
/// ponteiro de quem está embaixo (a mão do clique, o texto) não vale no
/// arraste.
class EditorDragCursor extends StatelessWidget {
  const EditorDragCursor({super.key});

  @override
  Widget build(BuildContext context) => const MouseRegion(
    cursor: SystemMouseCursors.grabbing,
    hitTestBehavior: HitTestBehavior.opaque,
    child: SizedBox.expand(),
  );
}
