import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/file_drop_target.dart';
import '../../../../core/adapters/injector.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import '../cubit/chat_attachments_cubit.dart';
import '../cubit/chat_composer_cubit.dart';
import '../cubit/chat_conversation_cubit.dart';
import '../cubit/chat_dictation_cubit.dart';
import 'chat_block_view.dart';
import 'chat_composer.dart';
import 'chat_drop_overlay.dart';
import 'chat_people.dart';
import 'chat_talk.dart';
import 'chat_thread_view.dart';
import 'dictation_button.dart';
import 'permission_trays.dart';
import 'size_reporter.dart';

/// A conversa de um nó sem terminal, no corpo do card: a thread privada dele,
/// o composer e as bandejas de permissão e pergunta. É a mesma peça do chat
/// da bancada, presa a um nó só.
///
/// No card, o modelo, o esforço e a voz já estão na faixa dele; fora do card
/// quem a abre os entrega em [traits], [talk] e [talkStarter], e liga o ditado.
class NodeConversation extends StatelessWidget {
  const NodeConversation({
    required this.workbenchId,
    required this.nodeId,
    this.onStop,
    this.traits,
    this.talk,
    this.talkStarter,
    this.dictates = false,
    super.key,
  });

  final String workbenchId;
  final String nodeId;
  final Widget? traits;
  final ChatTalk? talk;
  final Widget Function(Widget Function(VoidCallback? start) builder)?
  talkStarter;
  final bool dictates;

  /// O botão parar, quando o agente está com um turno em andamento.
  final VoidCallback? onStop;

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(create: (_) => inject<ChatConversationCubit>(workbenchId)),
      // Os turnos do nó, todos: o filtro da Geral não traz o que outro agente
      // pediu a ele.
      BlocProvider(
        create: (_) =>
            inject<NodeChatCubit>((workbenchId: workbenchId, nodeId: nodeId)),
      ),
      BlocProvider(
        create: (context) => inject<ChatComposerCubit>((
          workbenchId: workbenchId,
          threads: context.read<ChatConversationCubit>().threads,
        ))..openRoom(nodeId),
      ),
      BlocProvider(create: (_) => inject<ChatAttachmentsCubit>()),
      if (dictates) BlocProvider(create: (_) => inject<ChatDictationCubit>()),
    ],
    child: _Conversation(widget: this),
  );
}

class _Conversation extends StatefulWidget {
  const _Conversation({required this.widget});

  final NodeConversation widget;

  @override
  State<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends State<_Conversation> {
  NodeConversation get _node => widget.widget;
  final _thread = GlobalKey<ChatThreadViewState>();
  final _composer = FocusNode(debugLabel: 'node-composer');
  final _composerHeight = ValueNotifier<double>(0);
  StreamSubscription<void>? _sent;

  @override
  void initState() {
    super.initState();
    _sent = context.read<ChatComposerCubit>().sent.listen(
      (_) => _thread.currentState?.jumpToEnd(),
    );
  }

  @override
  void dispose() {
    unawaited(_sent?.cancel());
    _composer.dispose();
    _composerHeight.dispose();
    super.dispose();
  }

  static const _running = {'working', 'retrying', 'background'};

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ChatConversationCubit>();
    final composer = context.watch<ChatComposerCubit>();
    final attachments = context.read<ChatAttachmentsCubit>();
    final attached = context.watch<ChatAttachmentsCubit>().state.paths;
    final node = context.read<NodeChatCubit>();
    final nodeState = context.watch<NodeChatCubit>().state;
    return BlocBuilder<ChatConversationCubit, ChatConversationState>(
      builder: (context, state) {
        final me = state.participants
            .where((p) => p.id == _node.nodeId)
            .firstOrNull;
        // Só os pedidos deste nó: a bancada pode ter outros pedindo.
        final mine = ChatShown(
          blocks: state.blocks,
          participants: state.participants,
          permissions: [
            for (final p in state.permissions)
              if (p.agent == _node.nodeId ||
                  (me != null && p.address == me.address))
                p,
          ],
        );
        // Arquivo solto vira anexo; imagem arrastada fica fora da 1ª entrega
        // do ACP (sem `onImage`, o agente não recebe imagem).
        return ChatPeople(
          participants: state.participants,
          child: FileDropTarget(
            onFiles: attachments.add,
            overlay: const ChatDropOverlay(),
            child: Stack(
              children: [
                Positioned.fill(
                  child: ValueListenableBuilder<double>(
                    valueListenable: _composerHeight,
                    builder: (context, height, _) => ChatThreadView(
                      key: _thread,
                      blocks: nodeState.blocks,
                      busy: busyAgents(state.participants, _node.nodeId),
                      bottomInset: height,
                      mentions: const {},
                      onTop: node.loadMore,
                      actions: ChatRowActions(
                        onToggleStep: node.toggleStep,
                        onCycleGroup: node.cycleGroup,
                        onQuote: (key) =>
                            _thread.currentState?.revealMessage(key),
                        onLink: cubit.openLink,
                        onSendNow: node.sendNow,
                        onPreview: cubit.previewLink,
                        onReply: (block) {
                          composer.quote(block);
                          _composer.requestFocus();
                        },
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SizeReporter(
                    onHeight: (h) => _composerHeight.value = h,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ?_node.talk?.stage,
                        ChatComposer(
                          traits: _node.traits,
                          talk: _node.talk,
                          talkStarter: _node.talkStarter,
                          dictation: _node.dictates
                              ? ComposerDictation.of(
                                  context.watch<ChatDictationCubit>(),
                                )
                              : null,
                          focusNode: _composer,
                          onTyped: cubit.seen,
                          participants: [?me],
                          fixedTarget: true,
                          target: me,
                          quote: composer.state.quote,
                          onClearQuote: composer.clearQuote,
                          onComplete: composer.complete,
                          onSend: (typed) {
                            final text = attachments.take(typed);
                            if (text.isEmpty) return;
                            composer.send(text);
                          },
                          returned: composer.returned,
                          attachments: attached,
                          onRemoveAttachment: attachments.remove,
                          above: [
                            ...permissionTrays(mine, cubit),
                            if (_node.onStop != null && _isRunning(me))
                              // Row: o botão fica do tamanho dele; o Align esticava-o até
                              // a largura do composer.
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Button(
                                    key: const ValueKey('acp-stop'),
                                    label: 'Parar',
                                    size: ButtonSize.sm,
                                    onPressed: _node.onStop,
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _isRunning(ChatParticipantInfo? me) =>
      me != null && _running.contains(me.activity);
}
