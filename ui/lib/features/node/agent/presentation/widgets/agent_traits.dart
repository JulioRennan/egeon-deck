import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/adapters/injector.dart';
import '../cubit/agent_cubit.dart';
import 'agent_strip.dart';

/// As pastilhas modelo ▾ · esforço ▾ · contexto de um agente no composer do
/// chat, lidas do mesmo estado que a faixa do card mostra e com os mesmos
/// menus: trocar o modelo ou o esforço reinicia o terminal e a conversa
/// continua. Sem estado do core ainda, não desenha nada. Quem junta isto a
/// outra feature (o composer do chat) é a home.
class AgentTraits extends StatelessWidget {
  const AgentTraits({
    required this.workbenchId,
    required this.nodeId,
    super.key,
  });

  final String workbenchId;
  final String nodeId;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey('$workbenchId/$nodeId'),
    create: (_) =>
        inject<AgentCubit>((workbenchId: workbenchId, nodeId: nodeId)),
    child: BlocBuilder<AgentCubit, AgentState>(
      builder: (context, state) {
        if (state is! AgentShown) return const SizedBox.shrink();
        final cubit = context.read<AgentCubit>();
        return KeyedSubtree(
          key: const ValueKey('composer-traits'),
          child: AgentStrip(
            compact: true,
            status: state.status,
            agentName: nodeId,
            onModel: cubit.chooseModel,
            onMode: cubit.chooseMode,
            onEffortMove: cubit.moveEffort,
            onEffortAuto: cubit.toggleEffortAuto,
            onEffortSettle: cubit.settleEffort,
            onUltracode: (on) => cubit.setUltracode(on: on),
            onVoiceMode: (on) => cubit.setVoiceMode(on: on),
            onClear: cubit.clearConversation,
            onRestart: cubit.restartTerminal,
          ),
        );
      },
    ),
  );
}
