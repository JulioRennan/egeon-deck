import 'dart:async';

import 'package:egeon_client/features/node/queue/domain/entities/queues_on.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/bench_conversation_scope.dart';
import '../../../../commons/widgets/bench_glow.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../commons/widgets/file_drop_target.dart';
import '../../../../commons/widgets/shell_layers.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/adapters/path_picker.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../node/queue/domain/entities/queue_panel.dart';
import '../../di/chat_injection.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_room.dart';
import '../../domain/errors/chat_error.dart';
import '../cubit/chat_attachments_cubit.dart';
import '../cubit/chat_composer_cubit.dart';
import '../cubit/chat_conversation_cubit.dart';
import '../cubit/chat_file_quotes_cubit.dart';
import '../cubit/chat_pending_reviews_cubit.dart';
import '../cubit/chat_queue_cubit.dart';
import '../cubit/chat_send_mode_cubit.dart';
import '../cubit/chat_dictation_cubit.dart';
import '../cubit/chat_voice_cubit.dart';
import '../widgets/agent_sheet.dart';
import '../widgets/chat_block_view.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_drop_overlay.dart';
import '../widgets/chat_header.dart';
import '../widgets/chat_people.dart';
import '../widgets/chat_queue_panel.dart';
import '../widgets/only_chip.dart';
import '../widgets/chat_rooms.dart';
import '../widgets/chat_talk.dart';
import '../widgets/pending_review_line.dart';
import '../widgets/chat_thread_view.dart';
import '../widgets/chat_wallpaper.dart';
import '../widgets/composer_refusals.dart';
import '../widgets/permission_trays.dart';
import '../widgets/queue_edit_bar.dart';
import '../widgets/queue_strip.dart';
import '../widgets/size_reporter.dart';
import '../widgets/dictation_button.dart';
import '../widgets/voice_button.dart';

typedef ChatSelectable = Widget Function(FocusNode focus, Widget thread);

/// O chat de uma bancada: à esquerda a coluna das bancadas com as conversas
/// desta embaixo dela, à direita a thread e o composer. Só compõe; o cubit
/// nasce aqui, preso à bancada, e fecha a assinatura quando a bancada troca.
class ChatPage extends StatelessWidget {
  const ChatPage({
    required this.workbenchId,
    this.traitsFor,
    this.colorName,
    this.column,
    this.onEditAgent,
    this.onShowCanvas,
    this.skills,
    this.terminal,
    this.title = '',
    this.path,
    this.project,
    this.factsFor,
    this.talk,
    this.talkStarter,
    this.selectable,
    super.key,
  });

  /// O nome da bancada e, embaixo, o do projeto; sem projeto, a pasta dela.
  final String title;
  final String? path;
  final String? project;

  /// O modelo e o contexto na ficha do agente, que são de outra feature.
  final Widget Function(String nodeId)? factsFor;

  /// A conversa por voz com um agente daqui; nula, fora do modo voz.
  final ChatTalk? talk;

  /// Entrega o gesto de abrir o modo voz com o agente, onde a voz existe.
  final Widget Function(
    String nodeId,
    Widget Function(VoidCallback? start) builder,
  )?
  talkStarter;

  /// A seleção da thread com o que ela oferece (corrigir a pronúncia), que é de
  /// outra feature: quem a monta é a home. Sem isto, só a seleção.
  final ChatSelectable? selectable;

  /// O painel do terminal embaixo da conversa (decisão 94), que é de outra
  /// feature: quem o monta é a home.
  final ChatTerminal? terminal;

  /// As skills no chat, que são de outra feature: quem as monta é a home.
  final ChatSkills? skills;

  /// O papel e as regras do agente da conversa privada: o formulário do card,
  /// que é de outra feature; quem o abre é a home.
  final ValueChanged<String>? onEditAgent;

  /// Troca para o canvas da bancada.
  final VoidCallback? onShowCanvas;

  /// A largura da coluna das bancadas: a conversa começa depois dela.
  static const columnWidth = 324.0;

  /// A conversa mais estreita que ainda divide a largura com a coluna.
  static const minThread = 420.0;

  /// A coluna das bancadas, que recebe as conversas desta bancada para pôr
  /// embaixo dela: quem a monta é a casca. As conversas moram nos cubits
  /// daqui, por isso a coluna nasce dentro do chat. Sem ela, só as conversas.
  final Widget Function(Widget conversations)? column;

  /// A cor da bancada: o brilho dela contorna só a conversa, não a lista.
  final String? colorName;

  final String workbenchId;

  /// O "modelo · esforço" do agente que recebe, ao lado do enviar: quem junta o
  /// chat ao estado do agente é a home.
  final Widget Function(String nodeId)? traitsFor;

  ChatFeed _feed(BuildContext context) => (
    workbenchId: workbenchId,
    threads: context.read<ChatConversationCubit>().threads,
  );

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    key: ValueKey(workbenchId),
    providers: [
      BlocProvider(create: (_) => inject<ChatConversationCubit>(workbenchId)),
      BlocProvider(
        create: (context) => inject<ChatComposerCubit>(_feed(context)),
      ),
      BlocProvider(
        create: (context) => inject<ChatVoiceCubit>((
          workbenchId: workbenchId,
          events: context.read<ChatConversationCubit>().voiceEvents,
        )),
      ),
      BlocProvider(create: (context) => inject<ChatQueueCubit>(_feed(context))),
      BlocProvider(create: (_) => inject<ChatDictationCubit>()),
      BlocProvider(create: (_) => inject<ChatSendModeCubit>()),
      BlocProvider(create: (_) => inject<ChatAttachmentsCubit>()),
      BlocProvider(create: (_) => inject<ChatFileQuotesCubit>(workbenchId)),
      BlocProvider(create: (_) => inject<ChatPendingReviewsCubit>(workbenchId)),
    ],
    child: ComposerRefusals(
      child: _Chat(
        traitsFor: traitsFor,
        colorName: colorName,
        column: column,
        onEditAgent: onEditAgent,
        onShowCanvas: onShowCanvas,
        skills: skills,
        terminal: terminal,
        title: title,
        path: path,
        project: project,
        factsFor: factsFor,
        talk: talk,
        selectable: selectable,
        talkStarter: talkStarter,
      ),
    ),
  );
}

/// O terminal na conversa. O contexto é o da conversa: é nele que o painel da
/// bancada está ao alcance.
class ChatTerminal {
  const ChatTerminal({
    required this.panel,
    required this.onOpen,
    required this.onTalk,
  });

  /// A conversa com a faixa do terminal no rodapé, que vira o painel; `notice` é o que fica à vista quando o
  /// terminal ocupa tudo.
  final Widget Function({required Widget child, Widget? notice}) panel;

  /// O terminal de um agente, pela ficha dele.
  final void Function(BuildContext context, String agent) onOpen;

  /// Você foi falar com alguém: a conversa volta à vista.
  final void Function(BuildContext context) onTalk;
}

/// O que o chat mostra das skills (decisão 93): no privado, o botão do agente
/// (com o que ele recebe). As da bancada ficam no painel à esquerda da casca.
class ChatSkills {
  const ChatSkills({required this.agentButton, required this.onBenchDetail});

  /// O botão do agente; [peeks] é o ⇥ do menu / numa skill, que abre o
  /// popover já no detalhe dela.
  final Widget Function(String agentId, Stream<String> peeks) agentButton;

  /// O ⇥ do menu / numa skill na Geral: o detalhe dela no painel de skills.
  final ValueChanged<String> onBenchDetail;
}

class _Chat extends StatefulWidget {
  const _Chat({
    this.traitsFor,
    this.colorName,
    this.column,
    this.onEditAgent,
    this.onShowCanvas,
    this.skills,
    this.terminal,
    this.title = '',
    this.path,
    this.project,
    this.factsFor,
    required this.selectable,
    this.talk,
    this.talkStarter,
  });

  final String title;
  final String? path;
  final String? project;
  final Widget Function(String nodeId)? factsFor;
  final ChatSelectable? selectable;
  final ChatTalk? talk;
  final Widget Function(
    String nodeId,
    Widget Function(VoidCallback? start) builder,
  )?
  talkStarter;

  final ChatSkills? skills;
  final ChatTerminal? terminal;
  final Widget Function(String nodeId)? traitsFor;
  final String? colorName;
  final Widget Function(Widget conversations)? column;
  final ValueChanged<String>? onEditAgent;
  final VoidCallback? onShowCanvas;

  @override
  State<_Chat> createState() => _ChatState();
}

class _ChatState extends State<_Chat> {
  final _thread = GlobalKey<ChatThreadViewState>();
  final _selection = FocusNode(skipTraversal: true);

  /// A altura do composer que flutua: a conversa guarda esse espaço embaixo.
  final _composerHeight = ValueNotifier<double>(0);
  final _composer = FocusNode(debugLabel: 'composer');
  StreamSubscription<void>? _sent;
  StreamSubscription<void>? _arrivals;
  StreamSubscription<String>? _revealed;
  StreamSubscription<ChatError>? _revealFailures;

  /// O painel da fila ao lado da conversa.
  var _queueOpen = false;

  /// O ⇥ numa conversa privada: vai ao botão do agente, que abre o popover.
  final _peeks = StreamController<String>.broadcast();

  /// O ⇥ do menu / numa skill: o detalhe dela sem sair do chat.
  void _peek(String name, String? room) {
    if (room != null) {
      _peeks.add(name);
      return;
    }
    widget.skills?.onBenchDetail(name);
  }

  /// A conversa aberta, filtrada da thread uma vez por mudança: refiltrar a
  /// cada quadro daria à lista uma lista nova e ela tentaria segurar a leitura.
  ({List<ChatBlock> all, String? room, String? only, List<ChatBlock> shown})?
  _shown;

  /// Só a conversa com este agente na tela; nulo, a da bancada inteira.
  String? _only;

  List<ChatBlock> _blocksFor(List<ChatBlock> all, String? room) {
    final cached = _shown;
    if (cached != null &&
        identical(cached.all, all) &&
        cached.room == room &&
        cached.only == _only) {
      return cached.shown;
    }
    var shown = room == null
        ? benchBlocks(all, withPrivate: !privateRooms)
        : roomBlocks(all, room);
    if (_only case final only?) shown = onlyWith(shown, only);
    _shown = (all: all, room: room, only: _only, shown: shown);
    return shown;
  }

  @override
  void initState() {
    super.initState();
    // Cada mensagem sua leva a thread ao fim, de onde quer que esteja.
    final composer = context.read<ChatComposerCubit>();
    _sent = composer.sent.listen((_) => _thread.currentState?.jumpToEnd());
    _arrivals = composer.arrivals.listen((_) => _arrive(composer));
    _arrive(composer);
    // "Ver turno na conversa" (decisão 94): os blocos chegam antes do ok;
    // rola depois do quadro que os monta.
    final conversation = context.read<ChatConversationCubit>();
    _revealed = conversation.revealed.listen(
      (key) => WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) _thread.currentState?.revealMessage(key);
        })
        ..ensureVisualUpdate(),
    );
    _revealFailures = conversation.revealFailures.listen((error) {
      if (!mounted) return;
      showToast(
        context,
        tone: ToastTone.attention,
        title: 'Turno não encontrado',
        description: switch (error) {
          ChatRefused(:final message) => message,
          ChatOffline() => 'O app perdeu a conexão com o core.',
        },
      );
    });
    conversation.followReveals();
    _followTalk(null);
  }

  @override
  void didUpdateWidget(_Chat old) {
    super.didUpdateWidget(old);
    _followTalk(old.talk);
  }

  /// O modo voz abriu: o que se digitar vai a quem se fala, e já.
  void _followTalk(ChatTalk? before) {
    final talk = widget.talk;
    if (talk == null || talk.agent == before?.agent) return;
    // Fora da montagem: o destinatário e o modo são estado que ela lê.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final composer = context.read<ChatComposerCubit>();
      composer.state.room == null
          ? composer.focusOn(talk.agent)
          : composer.openRoom(talk.agent);
      final mode = context.read<ChatSendModeCubit>();
      if (mode.state is SendToQueue) mode.now();
      _thread.currentState?.jumpToEnd();
    });
  }

  /// A conversa pedida de fora (a paleta): depois do quadro, que a camada que
  /// pediu ainda devolve o foco a quem o tinha antes dela.
  void _arrive(ChatComposerCubit composer) {
    if (!composer.takeArrival()) return;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        _composer.requestFocus();
        _thread.currentState?.jumpToEnd();
      })
      ..ensureVisualUpdate();
  }

  /// Escolher alguém é para falar com ele: a conversa volta à vista, o teclado
  /// vai ao composer e o filtro de outro agente sai.
  void _pick(ChatComposerCubit composer, String? id) {
    widget.terminal?.onTalk(context);
    if (_only != null && _only != id) setState(() => _only = null);
    if (id == null) {
      composer.focusAll();
    } else if (composer.state.room != null) {
      composer.openRoom(id);
    } else {
      composer.focusOn(id);
    }
    _composer.requestFocus();
  }

  void _show(String? only) {
    setState(() => _only = only);
    _thread.currentState?.jumpToEnd();
  }

  Future<void> _attach(ChatAttachmentsCubit attachments) async {
    final files = await inject<PathPicker>().files();
    if (files.isEmpty || !mounted) return;
    attachments.add(files);
    _composer.requestFocus();
  }

  /// Abrir uma conversa na lista é para falar nela: o teclado vai ao composer,
  /// e a conversa nasce no fim, como num mensageiro.
  void _open(ChatComposerCubit composer, String? room) {
    composer.openRoom(room);
    _composer.requestFocus();
    _thread.currentState?.jumpToEnd();
  }

  /// O enviar decide pelo modo: salva o item em edição, põe na fila (para o
  /// agente em foco, se a fila ainda não existe) ou manda agora.
  void _send(String typed) {
    // Os anexos vão no texto, em Agora e em Fila: o item da fila só guarda
    // imagem, e o caminho no texto serve a qualquer arquivo.
    final text = context.read<ChatAttachmentsCubit>().take(typed);
    if (text.isEmpty) return;
    final composer = context.read<ChatComposerCubit>();
    final queue = context.read<ChatQueueCubit>();
    final mode = context.read<ChatSendModeCubit>();
    switch (mode.state) {
      case SendEditing(:final item?):
        queue.save(item, text);
        mode.finish();
      case SendEditing():
        unawaited(queue.resend(text));
        mode.finish();
        setState(() => _queueOpen = true);
      case SendToQueue():
        final target = composer.state.target;
        unawaited(
          queue.add(text, agent: target?.isAgent == true ? target!.id : null),
        );
      case SendNow():
        composer.send(
          text,
          takeQuotes: context.read<ChatFileQuotesCubit>().take,
        );
    }
  }

  QueueGestures _gestures(ChatQueueCubit queue, ChatSendModeCubit mode) =>
      QueueGestures(
        onEdit: (item, number) {
          mode.edit(item.id, number, item.text);
          _composer.requestFocus();
        },
        onRaise: queue.raise,
        onSendNow: queue.sendNow,
        onRemove: queue.remove,
        onPause: (paused) => queue.setPaused(paused: paused),
      );

  /// Na coluna, a linha da bancada é a conversa geral: abre e marca por aqui.
  Widget? _benchScope(ChatComposerCubit composer, Widget? column) =>
      column == null
      ? null
      : BenchConversationScope(
          benchOpen: composer.state.room == null,
          openBench: () => _open(composer, null),
          child: column,
        );

  @override
  void dispose() {
    unawaited(_sent?.cancel());
    unawaited(_arrivals?.cancel());
    unawaited(_revealed?.cancel());
    unawaited(_revealFailures?.cancel());
    unawaited(_peeks.close());
    _composer.dispose();
    _selection.dispose();
    _composerHeight.dispose();
    super.dispose();
  }

  Widget _selectable(Widget thread) =>
      widget.selectable?.call(_selection, thread) ??
      SelectableRegion(
        selectionControls: emptyTextSelectionControls,
        focusNode: _selection,
        child: thread,
      );

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ChatConversationCubit>();
    final composer = context.watch<ChatComposerCubit>();
    final queueCubit = context.read<ChatQueueCubit>();
    final queue = context.watch<ChatQueueCubit>().state;
    final modeCubit = context.read<ChatSendModeCubit>();
    final mode = context.watch<ChatSendModeCubit>().state;
    final voiceCubit = context.read<ChatVoiceCubit>();
    final voice = composerVoice(
      composer.state,
      context.watch<ChatVoiceCubit>().state,
    );
    final editing = switch (mode) {
      SendEditing(:final item) => item,
      _ => null,
    };
    final gestures = _gestures(queueCubit, modeCubit);
    final target = composer.state.target;
    final room = composer.state.room;
    final attachments = context.read<ChatAttachmentsCubit>();
    final attached = context.watch<ChatAttachmentsCubit>().state.paths;
    return BlocBuilder<ChatConversationCubit, ChatConversationState>(
      builder: (context, state) {
        final conversation = ValueListenableBuilder<double>(
          valueListenable: _composerHeight,
          builder: (context, composerHeight, _) {
            // O composer flutua (como o do canvas); o respiro embaixo é a
            // altura dele, a margem da camada e um pouco de ar.
            final inset = composerHeight == 0
                ? 0.0
                : composerHeight + ShellLayers.bottomMargin + ShellLayers.gap;
            final stack = Stack(
              children: [
                // O papel de parede atrás da thread, como num mensageiro.
                const Positioned.fill(child: ChatWallpaper()),
                Positioned.fill(
                  // A seleção é da thread inteira, não de cada texto.
                  child: _selectable(
                    ChatThreadView(
                      key: _thread,
                      blocks: _blocksFor(state.blocks, composer.state.room),
                      busy: busyAgents(
                        state.participants,
                        composer.state.room ?? _only,
                      ),
                      bottomInset: inset,
                      mentions: {
                        for (final p in state.participants)
                          if (p.isAgent) p.id,
                      },
                      onTop: cubit.loadMore,
                      actions: ChatRowActions(
                        onToggleStep: cubit.toggleStep,
                        onCycleGroup: cubit.cycleGroup,
                        onQuote: (key) =>
                            _thread.currentState?.revealMessage(key),
                        onLink: cubit.openLink,
                        onSendNow: cubit.sendNow,
                        onPreview: cubit.previewLink,
                        onReply: (block) {
                          composer.quote(block);
                          _composer.requestFocus();
                        },
                      ),
                    ),
                  ),
                ),
                if (_only case final only?)
                  Positioned(
                    top: EgeonSpace.s3,
                    left: 0,
                    right: 0,
                    child: OnlyChip(agent: only, onClear: () => _show(null)),
                  ),
                Positioned.fill(
                  child: ShellLayers(
                    composer: SizeReporter(
                      onHeight: (h) => _composerHeight.value = h,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ?widget.talk?.stage,
                          PendingReviewLine(room: room),
                          if (promptQueues)
                            QueueStrip(
                              state: queue,
                              gestures: gestures,
                              editing: editing,
                            ),
                          ChatComposer(
                            focusNode: _composer,
                            onTyped: cubit.seen,
                            margin: EdgeInsets.zero,
                            participants: state.participants,
                            onPickTarget: (id) => _pick(composer, id),
                            onPickAll: () => _pick(composer, null),
                            toAll: composer.state is ComposerToAll,
                            fixedTarget: room != null,
                            // Dois agentes pedindo ao mesmo tempo: uma faixa
                            // por pedido, na ordem do core, dentro do composer.
                            above: [
                              ...permissionTrays(state, cubit),
                              if (mode case SendEditing(:final number))
                                QueueEditBar(
                                  number: number,
                                  destinationId: queue.queue.destination,
                                  destination: queue.destination,
                                  onCancel: modeCubit.cancel,
                                ),
                            ],
                            target: target,
                            quote: composer.state.quote,
                            onClearQuote: composer.clearQuote,
                            fileQuotes: context
                                .watch<ChatFileQuotesCubit>()
                                .state,
                            onRemoveFileQuote: context
                                .read<ChatFileQuotesCubit>()
                                .remove,
                            onNextTarget: composer.focusNext,
                            onComplete: composer.complete,
                            onPeekSkill: widget.skills == null
                                ? null
                                : (name) => _peek(name, room),
                            onSend: _send,
                            mode: mode,
                            onQueueMode: promptQueues
                                ? (queued) => queued
                                      ? modeCubit.queue()
                                      : modeCubit.now()
                                : null,
                            onCancelEdit: modeCubit.cancel,
                            drafts: modeCubit.drafts,
                            returned: composer.returned,
                            attachments: attached,
                            onRemoveAttachment: attachments.remove,
                            onAttach: () => unawaited(_attach(attachments)),
                            talk: widget.talk,
                            talkStarter: switch (widget.talkStarter) {
                              final starter?
                                  when target?.isAgent == true &&
                                      composer.state is! ComposerToAll =>
                                (builder) => starter(target!.id, builder),
                              _ => null,
                            },
                            dictation: ComposerDictation.of(
                              context.watch<ChatDictationCubit>(),
                            ),
                            voice: voice,
                            // Da conversa de um agente sai privado, como o
                            // texto.
                            onVoiceHold: (agent) =>
                                voiceCubit.hold(agent, private: room != null),
                            onVoiceRelease: voiceCubit.release,
                            traits:
                                target?.isAgent == true &&
                                    composer.state is! ComposerToAll
                                ? widget.traitsFor?.call(target!.id)
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ChatHeader(
                  participants: state.participants,
                  title: widget.title,
                  path: widget.path,
                  project: widget.project,
                  selected: target?.id,
                  toAll: composer.state is ComposerToAll,
                  onPick: (id) => _pick(composer, id),
                  onPickAll: () => _pick(composer, null),
                  sheet: AgentSheetActions(
                    facts: widget.factsFor,
                    only: _only,
                    onOnly: _show,
                    onTerminal: switch (widget.terminal) {
                      final terminal? => (id) => terminal.onOpen(context, id),
                      null => null,
                    },
                    onCanvas: widget.onShowCanvas,
                    onEdit: widget.onEditAgent,
                  ),
                  queueCount: queue.next.length,
                  queueOpen: _queueOpen,
                  onToggleQueue: () => setState(() => _queueOpen = !_queueOpen),
                  skills: switch ((widget.skills, room)) {
                    (null, _) || (_, null) => null,
                    (final skills?, final agent?)
                        when state.participants.any(
                          (p) => p.id == agent && p.isAgent,
                        ) =>
                      skills.agentButton(agent, _peeks.stream),
                    _ => null,
                  },
                  onShowCanvas: widget.onShowCanvas,
                ),
                Expanded(
                  child: _withTerminal(
                    state,
                    cubit,
                    attachments,
                    LayoutBuilder(
                      builder: (context, box) {
                        final panel = (_queueOpen
                            ? ChatQueuePanel(
                                state: queue,
                                gestures: gestures,
                                editing: editing,
                                onClose: () =>
                                    setState(() => _queueOpen = false),
                                onView: (id) {
                                  if (privateRooms) return _open(composer, id);
                                  _pick(composer, id);
                                  _show(id);
                                },
                                onResend: (text) =>
                                    unawaited(queueCubit.resend(text)),
                                onEditResend: (text) {
                                  modeCubit.editResend(text);
                                  _composer.requestFocus();
                                },
                              )
                            : null);
                        // Em janela estreita o painel cobre a conversa em vez
                        // de espremê-la abaixo do que o composer precisa.
                        final beside =
                            box.maxWidth >=
                            ChatQueuePanel.width + QueuePanel.minThread;
                        return beside
                            ? Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(child: stack),
                                  ?panel,
                                ],
                              )
                            : Stack(
                                children: [
                                  Positioned.fill(child: stack),
                                  if (panel != null)
                                    Positioned(
                                      top: 0,
                                      right: 0,
                                      bottom: 0,
                                      child: panel,
                                    ),
                                ],
                              );
                      },
                    ),
                  ),
                ),
              ],
            );
          },
        );
        final rooms = ChatRooms(
          participants: state.participants,
          blocks: state.blocks,
          room: composer.state.room,
          onOpen: (room) => _open(composer, room),
          showBench: widget.column == null,
          showAgents: privateRooms,
        );
        const corner = BorderRadius.only(
          topLeft: Radius.circular(EgeonRadius.lg),
        );
        // A coluna no `obsidian`, a camada mais funda, sem vidro; a conversa
        // encosta no topo e nas bordas, só com o canto de cima à esquerda.
        return ChatPeople(
          participants: state.participants,
          child: ColoredBox(
            color: context.eg.obsidian,
            child: LayoutBuilder(
              builder: (context, box) => Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Só com as conversas privadas ligadas: sem elas a coluna
                  // teria só a Geral, que já é a aberta (ela vai ser
                  // reformulada). Num painel estreito (decisão 102) ela sai e a
                  // conversa fica com a largura toda.
                  if (privateRooms &&
                      (widget.column != null ||
                          state.participants.isNotEmpty) &&
                      box.maxWidth >= ChatPage.columnWidth + ChatPage.minThread)
                    SizedBox(
                      key: const ValueKey('chat-column'),
                      width: ChatPage.columnWidth,
                      child:
                          _benchScope(composer, widget.column?.call(rooms)) ??
                          SingleChildScrollView(
                            padding: const EdgeInsets.all(EgeonSpace.s3),
                            child: rooms,
                          ),
                    ),
                  Expanded(
                    child: ClipRRect(
                      key: const ValueKey('chat-conversation'),
                      borderRadius: corner,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Listener(
                            behavior: HitTestBehavior.translucent,
                            onPointerDown: (_) => cubit.seen(),
                            child: conversation,
                          ),
                          if (widget.colorName != null)
                            BenchGlow(
                              colorName: widget.colorName,
                              corners: corner,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// A conversa com o painel do terminal embaixo, se houver. O topo fica fora:
  /// com o terminal ocupando tudo, os agentes seguem à vista.
  Widget _withTerminal(
    ChatConversationState state,
    ChatConversationCubit cubit,
    ChatAttachmentsCubit attachments,
    Widget conversation,
  ) {
    // Solto em qualquer ponto da conversa, o arquivo vai para o composer; no
    // painel, é do terminal.
    final target = FileDropTarget(
      onFiles: attachments.add,
      onImage: (png) => unawaited(attachments.addPng(png)),
      overlay: const ChatDropOverlay(),
      child: conversation,
    );
    final terminal = widget.terminal;
    if (terminal == null) return target;
    final asks = permissionTrays(state, cubit, framed: true);
    return terminal.panel(
      notice: asks.isEmpty
          ? null
          : Column(
              mainAxisSize: MainAxisSize.min,
              spacing: EgeonSpace.s2,
              children: asks,
            ),
      child: target,
    );
  }
}
