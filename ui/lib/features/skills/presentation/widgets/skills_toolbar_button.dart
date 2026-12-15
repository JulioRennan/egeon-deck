import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../cubit/skills_panel_cubit.dart';

/// O botão Skills no grupo da bancada, na barra de ações do canvas: abre e
/// fecha o painel, e fica marcado enquanto ele está aberto.
class SkillsToolbarButton extends StatelessWidget {
  const SkillsToolbarButton({super.key});

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<SkillsPanelCubit, SkillsPanelState>(
        builder: (context, panel) => Button(
          key: const ValueKey('skills-button'),
          label: 'Skills',
          icon: EgIcons.skills,
          size: ButtonSize.sm,
          kind: ButtonKind.ghost,
          selected: panel is! SkillsPanelClosed,
          onPressed: context.read<SkillsPanelCubit>().toggle,
        ),
      );
}
