import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/preview_slot.dart';
import '../../../files/presentation/cubit/files_cubit.dart';
import '../../../files/presentation/widgets/files_actions.dart';
import '../../../preview/presentation/page/preview_split.dart';
import '../../../preview/presentation/page/preview_view.dart';
import '../../../preview/presentation/widgets/preview_window.dart';

/// A prévia que o agente abriu, à direita dos painéis da bancada (decisão
/// 101). A prévia é da feature dela; as abas da janela o core guarda no
/// layout de `files/<bancada>`, e é por ele que a casca as entrega.
class BenchPreview extends StatelessWidget {
  const BenchPreview({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final files = context.read<FilesCubit>();
    final layout = context.select((FilesCubit f) => f.layout);
    return PreviewSplit(
      width: layout.previewWidth,
      onWidth: files.setPreviewWidth,
      preview: layout.showsPreview
          ? PreviewWindow(
              workbenchId: files.workbenchId,
              tabs: layout.preview.tabs,
              active: layout.preview.active,
              openerOf: files.openerOf,
              onSelect: files.showPreview,
              onClose: files.closePreview,
              onNavigate: files.retabPreview,
              onTalkTo: FilesActions.maybeOf(context)?.onTalkTo,
            )
          : null,
      child: child,
    );
  }
}

/// A prévia que o editor pede pelo [PreviewSlot]: a mesma [PreviewView].
Widget benchPreviewView(PreviewRequest request) => Builder(
  key: ValueKey('preview-${request.tab}'),
  builder: (context) => PreviewView(
    workbenchId: request.workbenchId,
    tab: request.tab,
    opener: request.opener,
    onNavigate: request.onNavigate,
    onMissing: request.onMissing,
    onOpenFile: request.onOpenFile,
    onTalkTo: FilesActions.maybeOf(context)?.onTalkTo,
  ),
);
