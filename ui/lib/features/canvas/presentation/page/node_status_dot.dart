import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../../../node/card/presentation/widgets/card_state.dart';
import '../cubit/node_status_cubit.dart';

/// O ponto de estado de um nó (o mesmo do card), para mostrar fora do canvas.
/// Sem o estado ainda, nada.
class NodeStatusDot extends StatelessWidget {
  const NodeStatusDot({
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
        inject<NodeStatusCubit>((workbenchId: workbenchId, nodeId: nodeId)),
    child: BlocBuilder<NodeStatusCubit, NodeStatusState>(
      builder: (context, state) => switch (state) {
        NodeStatusUnknown() => const SizedBox.shrink(),
        NodeStatusShown(:final activity) => CardStateDot(
          key: ValueKey('node-status-$nodeId'),
          activity: activity,
        ),
      },
    ),
  );
}
