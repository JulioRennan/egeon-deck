import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/files_cubit.dart';
import '../widgets/preview_window.dart';

/// A bancada com a janela de prévia do agente à direita (decisão 101): é
/// dela, fora dos painéis, então canvas, chat e arquivos podem ir e vir sem
/// fechá-la; só o × da última aba a fecha. O divisor de 6 com a alça 2×32
/// arrasta a largura, que o core guarda no layout.
class PreviewSplit extends StatefulWidget {
  const PreviewSplit({required this.child, super.key});

  final Widget child;

  /// O mínimo de cada lado: a prévia e o resto da bancada.
  static const minPreview = EgeonEditorSize.minEditor;
  static const minMain = EgeonEditorSize.minMain;

  /// A largura da prévia dentro de [total], perto da [wanted] gravada.
  static double previewWidth(double total, double wanted) {
    final max = (total - minMain - divider).clamp(0.0, double.infinity);
    return wanted.clamp(minPreview.clamp(0.0, max), max);
  }

  static const divider = EgeonEditorSize.divider;

  @override
  State<PreviewSplit> createState() => _PreviewSplitState();
}

class _PreviewSplitState extends State<PreviewSplit> {
  /// A largura enquanto arrasta; solta, vai ao core.
  double? _dragging;

  @override
  Widget build(BuildContext context) {
    final layout = context.select((FilesCubit f) => f.layout);
    final c = context.eg;
    return LayoutBuilder(
      builder: (context, box) {
        final width = PreviewSplit.previewWidth(
          box.maxWidth,
          _dragging ?? layout.previewWidth,
        );
        // O conteúdo fica sempre no mesmo lugar da Row: abrir a prévia não
        // recria o canvas, o chat nem os terminais.
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: widget.child),
            if (layout.showsPreview) ...[
              MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  key: const ValueKey('preview-divider'),
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragUpdate: (d) => setState(
                    () => _dragging = PreviewSplit.previewWidth(
                      box.maxWidth,
                      (_dragging ?? width) - d.delta.dx,
                    ),
                  ),
                  onHorizontalDragEnd: (_) {
                    final next = _dragging;
                    setState(() => _dragging = null);
                    if (next != null) {
                      context.read<FilesCubit>().setPreviewWidth(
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
              SizedBox(
                width: width,
                child: ColoredBox(
                  color: c.obsidian,
                  child: const PreviewWindow(),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
