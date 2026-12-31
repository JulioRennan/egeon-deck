import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_client/features/node/agent/domain/entities/agent_status.dart';
import 'package:egeon_client/features/node/agent/domain/entities/model_choice.dart';
import 'package:egeon_client/features/node/agent/domain/repository/agent_repository.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/feed.dart';
import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/attempt.dart';
import '../../../../commons/widgets/bleed.dart';
import '../../../../commons/widgets/controls.dart';
import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/sheet.dart';
import '../../../../commons/widgets/touch_button.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/node_settings.dart';
import '../../../agent/presentation/widgets/dials.dart';
import '../cubit/chat_cubit.dart';

/// A gaveta de envio: para quem, com que modelo e esforço, e quando.
Future<void> showSendSheet(BuildContext context) {
  final chat = context.read<ChatCubit>();
  return showSheet<void>(
    context,
    (_) => BlocProvider.value(value: chat, child: const _SendSheet()),
  );
}

class _SendSheet extends StatelessWidget {
  const _SendSheet();

  @override
  Widget build(BuildContext context) => BlocBuilder<ChatCubit, ChatState>(
    builder: (context, state) => switch (state) {
      ChatOpening() => const SizedBox.shrink(),
      final ChatShown shown => _body(context, shown),
    },
  );

  Widget _body(BuildContext context, ChatShown state) {
    final c = context.eg;
    final chat = context.read<ChatCubit>();
    final one = state.everyone ? null : state.to.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Para', style: TouchType.bar),
        const SizedBox(height: 12),
        for (final (i, agent)
            in state.agents.where((a) => !a.isDead).indexed) ...[
          if (i > 0) const SizedBox(height: 2),
          _row(
            c,
            key: agent.id,
            label: agent.title,
            on: agent.id == one?.id,
            onPressed: () => chat.sendTo(agent.id),
            face: RoundFace(
              Persona.of(agent),
              activity: agent.activity,
              crown: agent.maestro,
              surface: c.carbon,
            ),
            text: _who(c, agent),
          ),
        ],
        if (one != null) ...[
          const SizedBox(height: 16),
          Feed<AgentStatus>(
            key: ValueKey(one.id),
            open: () => inject<AgentRepository>(chat.benchId).watch(one.id),
            builder: (context, status) => Column(
              spacing: 16,
              children: [
                Dials(
                  status: status,
                  onModel: (model) => attempt(
                    context,
                    () =>
                        inject<AgentRepository>(chat.benchId)
                            .choose(one.id, ModelPick(model)),
                  ),
                  onEffort: (effort) => attempt(
                    context,
                    () => inject<NodeSettings>().set(chat.benchId, one.id, {
                      'effort': effort,
                    }),
                  ),
                ),
                ContextRow(
                  benchId: chat.benchId,
                  agentId: one.id,
                  name: one.title,
                  status: status,
                ),
              ],
            ),
          ),
        ],
        if (promptQueues) ...[
          const SizedBox(height: 16),
          Text(
            'Ao enviar',
            style: TouchType.hint.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: 8),
          ButtonRow([
            TouchButton(
              key: const ValueKey('when-now'),
              label: 'Agora',
              kind: state.queued ? TouchKind.secondary : TouchKind.selected,
              onPressed: () => chat.queueNext(on: false),
            ),
            TouchButton(
              key: const ValueKey('when-queue'),
              label: 'Fila',
              icon: EgIcons.queue,
              kind: state.queued ? TouchKind.selected : TouchKind.secondary,
              // A fila é de um agente só.
              onPressed: one == null ? null : () => chat.queueNext(on: true),
            ),
          ]),
        ],
      ],
    );
  }

  static TextSpan _who(EgeonColors c, ChatParticipantInfo agent) {
    final about = (agent.description ?? agent.role ?? '').split('\n').first;
    return TextSpan(
      children: [
        named(agent.title, Persona.of(agent).tint(c)),
        TextSpan(
          text: ' $about',
          style: TouchType.small.copyWith(color: c.textSecondary),
        ),
      ],
    );
  }

  static Widget _row(
    EgeonColors c, {
    required String key,
    required String label,
    required bool on,
    required VoidCallback onPressed,
    required Widget face,
    required TextSpan text,
  }) => Semantics(
    selected: on,
    child: Pressable(
      key: ValueKey('send-to-$key'),
      semanticLabel: label,
      onPressed: onPressed,
      builder: (context, s) => Bleed(
        by: 4,
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: s.pressed
                ? c.steelActive
                : on
                ? c.accentSoft
                : EgeonColors.clear,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
          ),
          child: Row(
            children: [
              face,
              const SizedBox(width: 12),
              Expanded(
                child: Text.rich(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              RadioDot(on: on),
            ],
          ),
        ),
      ),
    ),
  );
}
