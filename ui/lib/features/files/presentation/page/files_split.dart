import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/files_cubit.dart';
import '../widgets/files_workbench.dart';
import '../widgets/preview_window.dart';

/// O canvas ou o chat com o editor de arquivos (ou a janela de prévia do
/// agente) ao lado (⌘⇧E): o divisor de 6
/// com a alça 2×32 arrasta a largura, que o core guarda no layout.
class FilesSplit extends StatefulWidget {
  const FilesSplit({required this.child, super.key});

  final Widget child;

  /// O mínimo de cada lado: o editor e o canvas ou o chat.
  static const minEditor = EgeonEditorSize.minEditor;
  static const minMain = EgeonEditorSize.minMain;

  /// A largura do editor dentro de [total], perto da [wanted] gravada.
  static double editorWidth(double total, double wanted) {
    final max = (total - minMain - divider).clamp(0.0, double.infinity);
    return wanted.clamp(minEditor.clamp(0.0, max), max);
  }

  static const divider = EgeonEditorSize.divider;

  @override
  State<FilesSplit> createState() => _FilesSplitState();
}

class _FilesSplitState extends State<FilesSplit> {
  /// A largura enquanto arrasta; solta, vai ao core.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final layout = context.select((FilesCubit f) => f.layout);
    final c = context.eg;
    return LayoutBuilder(
      builder: (context, box) {
        final width = FilesSplit.editorWidth(
          box.maxWidth,
          _dragging ?? layout.sideWidth,
        );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: widget.child),
            if (layout.side) ...[
              MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  key: const ValueKey('files-divider'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) => setState(
                    () => _dragging = FilesSplit.editorWidth(
                      box.maxWidth,
                      (_dragging ?? width) - d.delta.dx,
                    ),
                  ),
                  onHorizontalDragEnd: (_) {
                    final next = _dragging;
                    setState(() => _dragging = null);
                    if (next != null) {
                      context.read<FilesCubit>().setSideWidth(
                        next.roundToDouble(),
                      );
                    }
                  },
                  child: Container(
                    width: EgeonEditorSize.divider,
                    decoration: BoxDecoration(
                      color: c.obsidian,
                      border: Border(left: BorderSide(color: c.line)),
                    ),
                    alignment: Alignment.center,
                    child: Container(
                      width: 2,
                      height: EgeonEditorSize.grip,
                      decoration: BoxDecoration(
                        color: c.lineStrong,
                        borderRadius: BorderRadius.circular(EgeonSpace.s05),
                      ),
                    ),
                  ),
                ),
              ),
              // A janela de prévia do agente toma o lugar do editor, que
              // volta como estava (decisão 101).
              SizedBox(
                width: width,
                child: layout.showsPreview
                    ? const PreviewWindow()
                    : const FilesWorkbench(full: false),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// O que flutua sobre a bancada (o consumo, o painel de skills) recua para
/// não cobrir o editor ao lado.
class FilesSideInset extends StatelessWidget {
  const FilesSideInset({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final layout = context.select((FilesCubit f) => f.layout);
    if (!layout.side) return child;
    return LayoutBuilder(
      builder: (context, box) => Padding(
        padding: EdgeInsets.only(
          right:
              FilesSplit.editorWidth(box.maxWidth, layout.sideWidth) +
              FilesSplit.divider,
        ),
        child: child,
      ),
    );
  }
}
