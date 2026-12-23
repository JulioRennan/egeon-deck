import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/form_dialog.dart';
import '../cubit/files_cubit.dart';

enum _Unsaved { save, discard }

/// Fecha a aba de [path] no grupo [group]; com edição não salva que se
/// perderia, pergunta antes: Salvar, Descartar ou Cancelar.
Future<void> closeFileTab(BuildContext context, int group, String path) async {
  final files = context.read<FilesCubit>();
  if (!files.losesEdit(group, path)) return files.closeTab(group, path);
  final name = path.split('/').last;
  final choice = await showFormDialog<_Unsaved>(
    context,
    builder: (_, close) => FormDialogBody(
      title: 'Salvar $name antes de fechar?',
      message: 'O que você editou e não salvou se perde se fechar sem salvar.',
      actions: [
        FormDialogButton('Cancelar', onTap: close),
        FormDialogButton(
          'Descartar',
          key: const ValueKey('close-tab-discard'),
          onTap: () => close(_Unsaved.discard),
        ),
        FormDialogButton(
          'Salvar',
          key: const ValueKey('close-tab-save'),
          primary: true,
          onTap: () => close(_Unsaved.save),
        ),
      ],
    ),
  );
  switch (choice) {
    case _Unsaved.save:
      await files.saveAndClose(group, path);
    case _Unsaved.discard:
      files.discardAndClose(group, path);
    case null:
  }
}
