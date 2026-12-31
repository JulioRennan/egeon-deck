import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/agent_avatar.dart';
import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/agent_portrait.dart';
import '../../../../commons/widgets/eg/status.dart';
import '../../../../commons/widgets/moving_avatar.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../node/card/presentation/widgets/card_state.dart';
import '../../domain/entities/canvas_card.dart';
import '../cubit/node_status_cubit.dart';

/// O retrato de um agente da bancada, o mesmo do card e com o mesmo movimento,
/// para mostrar fora do canvas.
class NodePortrait extends StatelessWidget {
  const NodePortrait({
    required this.workbenchId,
    required this.nodeId,
    required this.size,
    super.key,
  });

  final String workbenchId;
  final String nodeId;
  final double size;

  @override
  Widget build(BuildContext context) => _NodeCard(
    workbenchId: workbenchId,
    nodeId: nodeId,
    builder: (context, card) {
      final c = context.eg;
      final sprite = agentAvatar(nodeId, chosen: card?.avatar);
      final status = card == null ? null : cardStatus(card.activity);
      return AgentPortrait(
        sprite,
        size: size,
        full: true,
        color: agentIdentity(nodeId, chosen: card?.color).color(c),
        // Como no chat: o encerrado fica na cor cheia.
        art: avatarMotion && status != null && status != Status.dead
            ? MovingAvatar(
                sprite,
                status: status,
                tint: cardStatusColor(c, status),
                size: size,
              )
            : null,
      );
    },
  );
}

/// O que o agente faz, como o card diz ao lado do nome, no estilo do texto em
/// volta.
class NodeRole extends StatelessWidget {
  const NodeRole({required this.workbenchId, required this.nodeId, super.key});

  final String workbenchId;
  final String nodeId;

  @override
  Widget build(BuildContext context) => _NodeCard(
    workbenchId: workbenchId,
    nodeId: nodeId,
    builder: (context, card) => Text(
      switch (card) {
        CanvasCard(:final description) when description.isNotEmpty =>
          description,
        _ => card?.cliName ?? '',
      },
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    ),
  );
}

class _NodeCard extends StatelessWidget {
  const _NodeCard({
    required this.workbenchId,
    required this.nodeId,
    required this.builder,
  });

  final String workbenchId;
  final String nodeId;

  /// O card é nulo até o canvas responder.
  final Widget Function(BuildContext context, CanvasCard? card) builder;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey('$workbenchId/$nodeId'),
    create: (_) =>
        inject<NodeStatusCubit>((workbenchId: workbenchId, nodeId: nodeId)),
    child: BlocBuilder<NodeStatusCubit, NodeStatusState>(
      builder: (context, state) => builder(context, switch (state) {
        NodeStatusUnknown() => null,
        NodeStatusShown(:final card) => card,
      }),
    ),
  );
}
