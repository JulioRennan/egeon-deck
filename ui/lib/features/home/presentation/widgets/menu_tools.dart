import 'package:egeon_client/features/library/domain/entities/library.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/menu_entry.dart';
import '../../../duo/presentation/cubit/duo_screen_cubit.dart';
import '../../../library/presentation/cubit/library_panel_cubit.dart';
import '../../../skills/presentation/cubit/skills_panel_cubit.dart';
import '../../../template/presentation/cubit/template_cubit.dart';
import '../cubit/shell_cubit.dart';

/// Skills, Componentes e Templates no menu lateral, aberto ([wide]) ou
/// recolhido: cada um abre e fecha o seu painel.
class MenuTools extends StatelessWidget {
  const MenuTools({required this.wide, super.key});

  final bool wide;

  @override
  Widget build(BuildContext context) {
    final skills = context.select<SkillsPanelCubit, bool>(
      (p) => p.state is! SkillsPanelClosed,
    );
    final section = context.select<LibraryPanelCubit, LibrarySection?>(
      (p) => p.state.section,
    );
    // As skills são as da bancada na tela: sem uma, não há o que abrir.
    final bench =
        context.select<ShellCubit, bool>(
          (s) => s.state.snapshot.focused != null,
        ) &&
        context.select<TemplateCubit, bool>(
          (t) => t.state is! TemplateOnScreen,
        ) &&
        context.select<DuoScreenCubit, bool>((d) => d.state.duo == null);
    final library = context.read<LibraryPanelCubit>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: wide
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: [
        if (bench)
          MenuEntry(
            key: const ValueKey('menu-skills'),
            icon: EgIcons.skills,
            label: 'Skills',
            wide: wide,
            selected: skills,
            onPressed: context.read<SkillsPanelCubit>().toggle,
          ),
        MenuEntry(
          key: const ValueKey('menu-components'),
          icon: EgIcons.components,
          label: 'Componentes',
          wide: wide,
          selected: section == LibrarySection.components,
          onPressed: () => library.toggle(LibrarySection.components),
        ),
        MenuEntry(
          key: const ValueKey('menu-templates'),
          icon: EgIcons.templates,
          label: 'Templates',
          wide: wide,
          selected: section == LibrarySection.templates,
          onPressed: () => library.toggle(LibrarySection.templates),
        ),
      ],
    );
  }
}
