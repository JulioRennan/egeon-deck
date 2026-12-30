import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/tool_button.dart';
import '../../../../theme/egeon_tokens.dart';
import 'package:egeon_client/features/library/domain/entities/library.dart';
import '../cubit/library_panel_cubit.dart';

/// Os botões do trilho que abrem os componentes e os templates.
class LibraryRailButtons extends StatelessWidget {
  const LibraryRailButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final panel = context.read<LibraryPanelCubit>();
    return BlocBuilder<LibraryPanelCubit, LibraryPanelState>(
      builder: (context, state) => Column(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s3,
        children: [
          for (final button in [
            ToolButton(
              key: const ValueKey('rail-components'),
              icon: EgIcons.robot,
              tooltip: 'Componentes',
              selected: state.section == LibrarySection.components,
              onPressed: () => panel.toggle(LibrarySection.components),
            ),
            ToolButton(
              key: const ValueKey('rail-templates'),
              icon: EgIcons.linkedNodes,
              tooltip: 'Templates',
              selected: state.section == LibrarySection.templates,
              onPressed: () => panel.toggle(LibrarySection.templates),
            ),
          ])
            GlassSurface(
              padding: const EdgeInsets.all(EgeonSpace.s1),
              child: button,
            ),
        ],
      ),
    );
  }
}
