import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:egeon_client/commons/utils/effort_names.dart';
import '../../../../../core/adapters/injector.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import '../../domain/entities/agent_status.dart';
import '../cubit/agent_cubit.dart';
import 'agent_strip.dart';

/// O modelo e o contexto de um agente na ficha dele no chat, do mesmo estado
/// que a faixa do card mostra. Sem estado do core ainda, não desenha nada.
class AgentFacts extends StatelessWidget {
  const AgentFacts({
    required this.workbenchId,
    required this.nodeId,
    super.key,
  });

  final String workbenchId;
  final String nodeId;

  static String _model(AgentStatus status) => [
    status.modelTitle,
    if (status.offersEffort && status.dial.label.isNotEmpty)
      effortName(status.dial.label),
  ].join(' · ');

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) =>
        inject<AgentCubit>((workbenchId: workbenchId, nodeId: nodeId)),
    child: BlocBuilder<AgentCubit, AgentState>(
      builder: (context, state) {
        if (state is! AgentShown) return const SizedBox.shrink();
        final c = context.eg;
        final status = state.status;
        final style = EgeonType.caption.copyWith(
          letterSpacing: 0,
          fontWeight: FontWeight.w400,
          color: c.textSecondary,
          decoration: TextDecoration.none,
        );
        return Column(
          key: const ValueKey('agent-facts'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              spacing: EgeonSpace.s3,
              children: [
                Text('Modelo', style: style),
                Expanded(
                  child: Text(
                    _model(status),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: style.copyWith(color: c.textPrimary),
                  ),
                ),
              ],
            ),
            if (status.context != null || status.offersModel)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Contexto', style: style),
                  // O respiro da pastilha fica para fora: o número alinha com
                  // o do modelo.
                  Transform.translate(
                    offset: const Offset(EgeonSpace.s2, 0),
                    child: ContextChip(
                      reading: status.context,
                      agentName: nodeId,
                      clearable: status.clearable,
                      wide: true,
                      onClear: context.read<AgentCubit>().clearConversation,
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    ),
  );
}
