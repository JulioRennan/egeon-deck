import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../commons/widgets/eg/button.dart';
import '../../../../../commons/widgets/eg/spinner.dart';
import '../../../../../core/adapters/injector.dart';
import '../../../../../theme/egeon_colors.dart';
import '../../../../../theme/egeon_tokens.dart';
import '../../../../../theme/egeon_type.dart';
import '../../../../chat/presentation/widgets/node_conversation.dart';
import '../../domain/entities/acp_status.dart';
import '../cubit/acp_cubit.dart';
import 'agent_traits.dart';

/// O corpo do card de um nó sem terminal (ACP): a conversa dele, ou o que
/// impede a conversa — subindo, pedindo login, ou o processo que saiu.
class AcpBody extends StatelessWidget {
  const AcpBody({
    required this.workbenchId,
    required this.nodeId,
    required this.status,
    super.key,
  });

  final String workbenchId;
  final String nodeId;
  final AcpStatus status;

  @override
  Widget build(BuildContext context) => BlocProvider(
    key: ValueKey('acp-$workbenchId-$nodeId'),
    create: (_) => inject<AcpCubit>((workbenchId: workbenchId, nodeId: nodeId)),
    // `builder`: o `context` do botão parar precisa estar abaixo do provider.
    child: Builder(
      builder: (context) => switch (status.phase) {
        AcpPhase.ready => NodeConversation(
          workbenchId: workbenchId,
          nodeId: nodeId,
          onStop: () => context.read<AcpCubit>().cancelTurn(),
          traits: AgentTraits(workbenchId: workbenchId, nodeId: nodeId),
        ),
        AcpPhase.starting => _Notice(
          key: const ValueKey('acp-starting'),
          text: status.detail ?? 'Subindo o agente…',
          busy: true,
        ),
        AcpPhase.login => _Login(status: status),
        AcpPhase.exited => _Notice(
          key: const ValueKey('acp-exited'),
          text: status.detail ?? 'O agente saiu.',
        ),
      },
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, this.busy = false, super.key});

  final String text;
  final bool busy;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(EgeonSpace.s6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy) ...[const Spinner(), const SizedBox(height: EgeonSpace.s3)],
          Text(
            text,
            textAlign: TextAlign.center,
            style: EgeonType.small.copyWith(
              color: context.eg.textSecondary,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Login extends StatelessWidget {
  const _Login({required this.status});

  final AcpStatus status;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AcpCubit>().state;
    final cubit = context.read<AcpCubit>();
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(EgeonSpace.s6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              status.detail ?? 'O agente pede que você entre.',
              textAlign: TextAlign.center,
              style: EgeonType.small.copyWith(
                color: context.eg.textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
            const SizedBox(height: EgeonSpace.s3),
            for (final method in status.methods) ...[
              Button(
                key: ValueKey('acp-login-${method.id}'),
                label: method.name,
                loading: state is AcpLoggingIn && state.method == method.id,
                onPressed: state is AcpLoggingIn
                    ? null
                    : () => cubit.login(method.id),
              ),
              const SizedBox(height: EgeonSpace.s2),
            ],
            if (state case AcpRefused(:final message))
              Text(
                message,
                textAlign: TextAlign.center,
                style: EgeonType.caption.copyWith(
                  color: context.eg.danger,
                  decoration: TextDecoration.none,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
