import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/layer.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_palette_cubit.dart';
import '../widgets/files_actions.dart';
import '../widgets/files_palette.dart';

/// Abre o ⌘P sobre a tela. A camada mora no `Overlay` da raiz, fora da árvore
/// da bancada: o [FilesCubit] e as ações vão junto.
Layer showFilesPalette(
  BuildContext context, {
  required void Function(PaletteCommand command) onCommand,
  VoidCallback? onClosed,
}) {
  final files = context.read<FilesCubit>();
  final actions = FilesActions.maybeOf(context);
  return showLayer(
    context,
    barrierColor: context.eg.scrim,
    onClosed: onClosed,
    builder: (context, layer) => BlocProvider.value(
      value: files,
      child: BlocProvider(
        create: (_) => inject<FilesPaletteCubit>((
          workbenchId: files.workbenchId,
          activePath: files.layout.activeFile,
        )),
        child: FilesActions(
          onQuote: actions?.onQuote,
          onSendTo: actions?.onSendTo,
          defaultAgent: actions?.defaultAgent,
          onShowTurn: actions?.onShowTurn,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              EgeonSpace.s4,
              FilesPalette.top,
              EgeonSpace.s4,
              EgeonSpace.s4,
            ),
            child: Align(
              alignment: Alignment.topCenter,
              child: LayerEntrance(
                offset: const Offset(0, -4),
                child: FilesPalette(
                  onClose: layer.close,
                  onCommand: (command) {
                    layer.close();
                    onCommand(command);
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
