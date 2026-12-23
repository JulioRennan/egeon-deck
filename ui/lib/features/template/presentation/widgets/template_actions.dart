import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/form_dialog.dart';
import '../../domain/entities/template_board.dart';
import '../cubit/template_cubit.dart';

/// Abre [source] no modo canvas; com outro aberto e mudado, pergunta antes.
Future<void> openTemplate(BuildContext context, TemplateSource source) async {
  final cubit = context.read<TemplateCubit>();
  if (!await leaveTemplate(context)) return;
  await cubit.open(source);
}

/// Sai do modo canvas do template. Falso, a pessoa preferiu ficar.
Future<bool> leaveTemplate(BuildContext context) async {
  final cubit = context.read<TemplateCubit>();
  if (cubit.unsaved) {
    final discard = await confirmDialog(
      context,
      title: 'Sair sem salvar o template?',
      message: 'O que você mudou nele se perde.',
      confirmLabel: 'Descartar',
      destructive: true,
    );
    if (!discard) return false;
  }
  cubit.leave();
  return true;
}

/// Falso, a pessoa desistiu ou não deu.
Future<bool> renameTemplate(BuildContext context) async {
  final cubit = context.read<TemplateCubit>();
  final state = cubit.state;
  if (state is! TemplateOnScreen) return false;
  final name = await promptDialog(
    context,
    title: 'Nome do template',
    confirmLabel: 'Usar nome',
    initial: state.board.name,
    placeholder: 'nome do template',
  );
  if (name == null || name.trim().isEmpty) return false;
  return cubit.rename(name);
}

/// Salva; sem nome, pede um antes, e com o nome de outro pergunta se é para
/// ficar no lugar dele.
Future<void> saveTemplate(BuildContext context) async {
  final cubit = context.read<TemplateCubit>();
  final state = cubit.state;
  if (state is! TemplateEditing) return;
  if (state.board.name.isEmpty && !await renameTemplate(context)) return;
  final saved = await cubit.save();
  if (saved == null || !saved.exists || !context.mounted) return;
  final replace = await confirmDialog(
    context,
    title: 'Já existe um template "${saved.name}"',
    message: 'Salvar este no lugar dele?',
    confirmLabel: 'Substituir',
  );
  if (replace) await cubit.save(replace: true);
}
