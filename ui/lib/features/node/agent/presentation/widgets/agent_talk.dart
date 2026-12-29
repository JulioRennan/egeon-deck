import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/adapters/injector.dart';
import '../cubit/agent_cubit.dart';

/// Quem abre o modo voz com o agente, para o composer do chat: entrega a
/// [builder] o gesto, ou nulo onde a voz não está instalada. Quem junta isto a
/// outra feature é a home.
class AgentTalk extends StatelessWidget {
  const AgentTalk({
    required this.workbenchId,
    required this.nodeId,
    required this.builder,
    super.key,
  });

  final String workbenchId;
  final String nodeId;
  final Widget Function(VoidCallback? start) builder;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey('$workbenchId/$nodeId'),
    create: (_) =>
        inject<AgentCubit>((workbenchId: workbenchId, nodeId: nodeId)),
    child: BlocSelector<AgentCubit, AgentState, bool>(
      selector: (state) =>
          state is AgentShown && state.status.voiceMode != null,
      builder: (context, available) => builder(
        available
            ? () => context.read<AgentCubit>().setVoiceMode(on: true)
            : null,
      ),
    ),
  );
}
