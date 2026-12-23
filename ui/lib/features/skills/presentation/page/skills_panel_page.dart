import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../cubit/skills_cubit.dart';
import '../cubit/skills_panel_cubit.dart';
import '../widgets/agent_faces.dart';
import '../widgets/skills_failures.dart';
import '../widgets/skills_panel.dart';

/// O painel de skills da bancada em foco, na coluna à esquerda das bancadas.
/// Some quando o painel está fechado; o quadro da bancada nasce com ele.
class SkillsPanelPage extends StatelessWidget {
  const SkillsPanelPage({
    required this.workbenchId,
    required this.benchName,
    this.benchColor,
    this.faces = const AgentFaces(),
    super.key,
  });

  /// Como cada agente aparece, que é do canvas: a casca o monta.
  final AgentFaces faces;

  final String workbenchId;
  final String benchName;
  final Color? benchColor;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<SkillsPanelCubit, SkillsPanelState>(
        builder: (context, panel) => switch (panel) {
          SkillsPanelClosed() => const SizedBox.shrink(),
          _ => BlocProvider(
            key: ValueKey(workbenchId),
            create: (_) => inject<SkillsCubit>(workbenchId),
            child: SkillsFailures(
              child: SkillsPanel(
                panel: panel,
                benchName: benchName,
                benchColor: benchColor,
                faces: faces,
              ),
            ),
          ),
        },
      );
}
