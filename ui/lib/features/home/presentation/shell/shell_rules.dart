import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../duo/presentation/cubit/duo_screen_cubit.dart';
import '../../../duo/presentation/cubit/duos_cubit.dart';
import '../../../library/presentation/cubit/library_panel_cubit.dart';
import '../../../skills/presentation/cubit/skills_panel_cubit.dart';
import '../../../template/presentation/cubit/template_cubit.dart';
import '../cubit/shell_cubit.dart';

/// O que uma parte da casca provoca em outra. Ao lado do trilho cabe um painel
/// por vez: abrir a barra lateral, as skills ou a biblioteca fecha os outros
/// dois.
class ShellRules extends StatelessWidget {
  const ShellRules({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) => MultiBlocListener(
    listeners: [
      BlocListener<ShellCubit, ShellState>(
        listenWhen: (a, b) => a is ShellCollapsed && b is! ShellCollapsed,
        listener: (context, _) {
          context.read<SkillsPanelCubit>().hide();
          context.read<LibraryPanelCubit>().hide();
        },
      ),
      BlocListener<SkillsPanelCubit, SkillsPanelState>(
        listenWhen: (a, b) => a is SkillsPanelClosed && b is! SkillsPanelClosed,
        listener: (context, _) {
          context.read<ShellCubit>().setCollapsed(true);
          context.read<LibraryPanelCubit>().hide();
        },
      ),
      BlocListener<LibraryPanelCubit, LibraryPanelState>(
        listenWhen: (a, b) =>
            a is LibraryPanelClosed && b is! LibraryPanelClosed,
        listener: (context, _) {
          context.read<ShellCubit>().setCollapsed(true);
          context.read<SkillsPanelCubit>().hide();
        },
      ),
      // Monta-se um template com os componentes ao lado; salvo, ele
      // aparece na lista dos templates.
      BlocListener<TemplateCubit, TemplateState>(
        listenWhen: (a, b) => a.runtimeType != b.runtimeType,
        listener: (context, template) {
          final library = context.read<LibraryPanelCubit>();
          if (template is TemplateOnScreen) {
            context.read<DuoScreenCubit>().hide();
          }
          switch (template) {
            case TemplateEditing():
              library.show(LibrarySection.components);
            case TemplateReading(:final board):
              library.show(LibrarySection.templates, highlight: board.name);
            case TemplateClosed() || TemplateOpening():
              break;
          }
        },
      ),
      // Apagado, o Duo não deixa uma tela vazia para trás.
      BlocListener<DuosCubit, DuosState>(
        listener: (context, duos) {
          final screen = context.read<DuoScreenCubit>();
          if (screen.state.duo case final duo?
              when duos.board.duo(duo) == null) {
            screen.hide();
          }
        },
      ),
    ],
    child: child,
  );
}
