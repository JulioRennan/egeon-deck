import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../node/terminal/presentation/widgets/terminal_body.dart';
import '../../../../core/adapters/injector.dart';
import '../../domain/entities/chat_block.dart';
import '../../domain/entities/chat_participant.dart';
import '../../domain/entities/chat_room.dart';
import '../../di/chat_injection.dart';
import '../cubit/chat_composer_cubit.dart';
import '../cubit/chat_conversation_cubit.dart';
import '../widgets/chat_block_view.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_thread_view.dart';
import '../widgets/chat_wallpaper.dart';
import '../widgets/chat_rooms.dart';
import '../widgets/permission_trays.dart';
import '../widgets/size_reporter.dart';
import '../../../../commons/widgets/bench_glow.dart';
import '../../../../commons/widgets/shell_layers.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';

/// O chat de uma bancada: à esquerda a coluna das bancadas com as conversas
/// desta embaixo dela, à direita a thread e o composer. Só compõe; o cubit
/// nasce aqui, preso à bancada, e fecha a assinatura quando a bancada troca.
class ChatPage extends StatelessWidget {
  const ChatPage({
    required this.workbenchId,
    this.traitsFor,
    this.colorName,
    this.column,
    super.key,
  });

  /// A largura da coluna das bancadas: a conversa começa depois dela.
  static const columnWidth = 324.0;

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
    ],
    child: _Chat(traitsFor: traitsFor, colorName: colorName, column: column),
  );
}

class _Chat extends StatefulWidget {
  const _Chat({this.traitsFor, this.colorName, this.column});

  final Widget Function(String nodeId)? traitsFor;
  final String? colorName;
  final Widget Function(Widget conversations)? column;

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

  /// A conversa aberta, filtrada da thread uma vez por mudança: refiltrar a
  /// cada quadro daria à lista uma lista nova e ela tentaria segurar a leitura.
  ({List<ChatBlock> all, String? room, List<ChatBlock> shown})? _shown;

  List<ChatBlock> _blocksFor(List<ChatBlock> all, String? room) {
    final cached = _shown;
    if (cached != null && identical(cached.all, all) && cached.room == room) {
      return cached.shown;
    }
    final shown = room == null ? benchBlocks(all) : roomBlocks(all, room);
    _shown = (all: all, room: room, shown: shown);
    return shown;
  }

  @override
  void initState() {
    super.initState();
    // Cada mensagem sua leva a thread ao fim, de onde quer que esteja.
    _sent = context.read<ChatComposerCubit>().sent.listen(
      (_) => _thread.currentState?.jumpToEnd(),
    );
  }

  /// Escolher alguém na coluna é para falar com ele: o teclado vai ao
  /// composer, mesmo quando o escolhido é um shell e o terminal aparece.
  void _pick(ChatComposerCubit composer, String id) {
    composer.focusOn(id);
    _composer.requestFocus();
  }

  /// Abrir uma conversa na lista é para falar nela: o teclado vai ao composer,
  /// e a conversa nasce no fim, como num mensageiro.
  void _open(ChatComposerCubit composer, String? room) {
    composer.openRoom(room);
    _composer.requestFocus();
    _thread.currentState?.jumpToEnd();
  }

  @override
  void dispose() {
    unawaited(_sent?.cancel());
    _composer.dispose();
    _selection.dispose();
    _composerHeight.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ChatConversationCubit>();
    final composer = context.watch<ChatComposerCubit>();
    final target = composer.state.target;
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
            return Stack(
              children: [
                // O papel de parede atrás da thread, como num mensageiro.
                const Positioned.fill(child: ChatWallpaper()),
                Positioned.fill(
                  child: switch (composer.state) {
                    // O shell em foco no lugar da thread: o mesmo terminal do
                    // canvas, sem tomar o teclado do composer.
                    ComposerToShell(
                      target: ChatParticipantInfo(:final screen?),
                    ) =>
                      Padding(
                        padding: EdgeInsets.only(bottom: inset),
                        child: TerminalBody(
                          key: ValueKey('chat-terminal-$screen'),
                          nodeId: screen,
                        ),
                      ),
                    // A seleção é da thread inteira, não de cada texto.
                    _ => SelectableRegion(
                      selectionControls: emptyTextSelectionControls,
                      focusNode: _selection,
                      child: ChatThreadView(
                        key: _thread,
                        blocks: _blocksFor(state.blocks, composer.state.room),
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
                        ),
                      ),
                    ),
                  },
                ),
                Positioned.fill(
                  child: ShellLayers(
                    composer: SizeReporter(
                      onHeight: (h) => _composerHeight.value = h,
                      child: ChatComposer(
                        focusNode: _composer,
                        margin: EdgeInsets.zero,
                        participants: state.participants,
                        onPickTarget: (id) => _pick(composer, id),
                        // Dois agentes pedindo ao mesmo tempo: uma faixa por
                        // pedido, na ordem do core, dentro do composer.
                        above: permissionTrays(state, cubit),
                        target: target,
                        quote: composer.state.quote,
                        onClearQuote: composer.clearQuote,
                        onNextTarget: composer.focusNext,
                        onComplete: composer.complete,
                        onSend: composer.send,
                        traits: target?.isAgent == true
                            ? widget.traitsFor?.call(target!.id)
                            : null,
                      ),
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
        );
        const corner = BorderRadius.only(
          topLeft: Radius.circular(EgeonRadius.lg),
        );
        // A coluna no `obsidian`, a camada mais funda, sem vidro; a conversa
        // encosta no topo e nas bordas, só com o canto de cima à esquerda.
        return ColoredBox(
          color: context.eg.obsidian,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sozinho (sem a casca), o chat só abre a coluna quando há com
              // quem conversar.
              if (widget.column != null || state.participants.isNotEmpty)
                SizedBox(
                  key: const ValueKey('chat-column'),
                  width: ChatPage.columnWidth,
                  child:
                      widget.column?.call(rooms) ??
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
                      conversation,
                      if (widget.colorName != null)
                        BenchGlow(colorName: widget.colorName, corners: corner),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
