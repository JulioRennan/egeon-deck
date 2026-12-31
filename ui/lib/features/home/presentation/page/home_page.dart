import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/bench_identity.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/domain/entities/bench_panels.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../canvas/presentation/page/node_face.dart';
import '../../../canvas/presentation/page/node_status_dot.dart';
import '../../../chat/presentation/page/chat_page.dart';
import '../../../chat/presentation/widgets/bench_agents.dart';
import '../../../chat/presentation/widgets/chat_file_links.dart';
import '../../../chat/presentation/widgets/chat_talk.dart';
import '../../../files/presentation/page/files_panel_page.dart';
import '../../../files/presentation/widgets/files_actions.dart';
import '../../../files/presentation/widgets/files_card_badge.dart';
import '../../../files/presentation/widgets/files_step_chip.dart';
import '../../../node/agent/presentation/widgets/agent_facts.dart';
import '../../../node/agent/presentation/widgets/agent_talk.dart';
import '../../../node/agent/presentation/widgets/agent_traits.dart';
import '../../../node/agent/presentation/widgets/node_form.dart';
import '../../../skills/presentation/page/skills_scope.dart';
import '../../../skills/presentation/widgets/agent_skills_button.dart';
import '../../../skills/presentation/cubit/skills_panel_cubit.dart';
import '../../../voice/domain/entities/voice_conversation.dart';
import '../../../voice/presentation/cubit/voice_cubit.dart';
import '../../../voice/presentation/cubit/voice_words_cubit.dart';
import '../../../voice/presentation/widgets/pronounceable_region.dart';
import '../../../voice/presentation/widgets/voice_stage.dart';
import '../cubit/shell_cubit.dart';
import '../cubit/terminal_dock_cubit.dart';
import '../widgets/home_content.dart';
import '../widgets/settings_dialog.dart';
import '../widgets/terminal_dock.dart';
import '../widgets/workbench_canvas.dart';
import 'home_shell_page.dart';

/// Os passos `±`/leitura do chat (no chat e nos cards ACP) ganham o chip do
/// arquivo, que abre no editor ao lado (decisão 94).
Widget _fileLinks(Widget child) => ChatFileLinks(
  chip: (node, path, {counts}) => FilesStepChip(path: path, counts: counts),
  turn: (files) => FilesTurnChips(files: files),
  child: child,
);

class HomePage extends StatelessWidget {
  const HomePage({this.title = 'Egeon Deck', super.key});

  /// O nome do flavor ("Egeon Deck (dev)"), para o que diz de qual app é.
  final String title;

  @override
  Widget build(BuildContext context) {
    // Sem bancada na tela, o vazio com o aviso de conexão; com ela, o canvas
    // ou o chat.
    return ColoredBox(
      color: context.eg.obsidian,
      child: HomeShellPage(
        title: title,
        canvas: (context, bench) => bench == null
            ? const HomeContent()
            : _fileLinks(_BenchCanvas(bench: bench)),
        files: (context, bench) => _fileLinks(
          _whileTalking(
            bench,
            (context, talking) => BenchAgents(
              workbenchId: bench.id,
              quiet: bench.panels.isOpen(PanelKind.chat),
              parts: MiniChatParts(
                traitsFor: (nodeId) =>
                    AgentTraits(workbenchId: bench.id, nodeId: nodeId),
                talkStarter: (nodeId, builder) => AgentTalk(
                  workbenchId: bench.id,
                  nodeId: nodeId,
                  builder: builder,
                ),
                talk: talking == null ? null : _chatTalk(context, talking),
              ),
              face: (node, size) =>
                  NodePortrait(workbenchId: bench.id, nodeId: node, size: size),
              child: _BenchFiles(chatOpen: bench.panels.isOpen(PanelKind.chat)),
            ),
          ),
        ),
        chat: (context, bench) => SkillsScope(
          workbenchId: bench.id,
          child: _fileLinks(
            _whileTalking(
              bench,
              (context, talking) => ChatPage(
                workbenchId: bench.id,
                talk: talking == null ? null : _chatTalk(context, talking),
                selectable: (focus, thread) => BlocProvider(
                  lazy: false,
                  create: (_) => inject<VoiceWordsCubit>(),
                  child: PronounceableRegion(focusNode: focus, child: thread),
                ),
                talkStarter: (nodeId, builder) => AgentTalk(
                  workbenchId: bench.id,
                  nodeId: nodeId,
                  builder: builder,
                ),
                skills: _chatSkills(context, bench),
                title: bench.name,
                path: bench.path,
                project: bench.project,
                terminal: ChatTerminal(
                  panel: ({required child, notice}) =>
                      TerminalDock(notice: notice, child: child),
                  onOpen: (context, agent) =>
                      context.read<TerminalDockCubit>().openAgent(agent),
                  onTalk: (context) =>
                      context.read<TerminalDockCubit>().restore(),
                ),
                colorName: bench.color,
                traitsFor: (nodeId) =>
                    AgentTraits(workbenchId: bench.id, nodeId: nodeId),
                factsFor: (nodeId) =>
                    AgentFacts(workbenchId: bench.id, nodeId: nodeId),
                onEditAgent: (nodeId) => unawaited(
                  showNodeForm(
                    context,
                    workbenchId: bench.id,
                    benchName: bench.name,
                    nodeId: nodeId,
                    root: bench.path,
                  ),
                ),
                // Ainda não há como pôr um nó em foco no canvas de fora dele: só
                // abre o painel.
                onShowCanvas: () => context.read<ShellCubit>().showPanel(
                  PanelKind.canvas,
                  benchId: bench.id,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Com o agente de [bench] que está na conversa por voz, se houver. Só abrir,
  /// fechar ou trocar de agente refaz o chat: as peças da voz ouvem o resto
  /// sozinhas.
  Widget _whileTalking(
    Workbench bench,
    Widget Function(BuildContext context, String? talking) builder,
  ) => BlocSelector<VoiceCubit, VoiceState, String?>(
    selector: (state) => switch (state) {
      VoiceOpen(
        conversation: VoiceConversation(
          partner: VoiceWithAgent(:final workbenchId, :final nodeId),
        ),
      )
          when workbenchId == bench.id =>
        nodeId,
      _ => null,
    },
    builder: builder,
  );

  /// O modo voz no chat (docs/05-voz.md): a esfera em cima da barra e, nela, o
  /// mudo, o encerrar e as vozes.
  ChatTalk _chatTalk(BuildContext context, String agent) => ChatTalk(
    agent: agent,
    stage: const VoiceStage(),
    controls: const [VoiceMuteButton(), VoiceCloseButton()],
    menu: () => voiceMenu(
      context.read<VoiceCubit>(),
      onWords: () => const VoiceWordsRequested().dispatch(context),
    ),
  );

  /// As skills no chat (decisão 93): o botão do agente no privado, o botão e
  /// o painel da bancada na Geral. "Abrir biblioteca" troca para o canvas.
  ChatSkills _chatSkills(BuildContext context, Workbench bench) {
    final color = bench.color == null
        ? null
        : BenchIdentity.of(bench.color).color(context.eg);
    void canvas() => context.read<ShellCubit>().showPanel(
      PanelKind.canvas,
      benchId: bench.id,
    );
    Widget status(String node) =>
        NodeStatusDot(workbenchId: bench.id, nodeId: node);
    return ChatSkills(
      agentButton: (nodeId, peeks) => AgentSkillsButton(
        nodeId: nodeId,
        benchName: bench.name,
        benchColor: color,
        onShowCanvas: canvas,
        peeks: peeks,
        agentStatus: status,
      ),
      onBenchDetail: context.read<SkillsPanelCubit>().showDetail,
    );
  }
}

/// Os arquivos com os agentes na lateral: a marca de um pedido abre o mini chat do
/// agente dele (decisão 125).
class _BenchFiles extends StatelessWidget {
  const _BenchFiles({required this.chatOpen});

  final bool chatOpen;

  @override
  Widget build(BuildContext context) => FilesActions(
    onTalkTo: (node) => BenchAgents.open(context, node),
    onShowTurn: FilesActions.maybeOf(context)?.onShowTurn,
    child: FilesPanelPage(
      agents: const AgentsStrip(),
      // Com o chat aberto, o terminal é o do pé dele: o mesmo terminal em dois
      // lugares teria dois donos de tamanho.
      panel: (editors) => TerminalDock(
        shown: !chatOpen,
        followCanvas: true,
        shellsOnly: true,
        child: editors,
      ),
    ),
  );
}

/// O canvas da bancada na tela, com a pastilha dos arquivos nos cards.
class _BenchCanvas extends StatelessWidget {
  const _BenchCanvas({required this.bench});

  final Workbench bench;

  @override
  Widget build(BuildContext context) {
    // A barra lateral não cobre mais o canvas: aberta, ela o empurra.
    return WorkbenchCanvas(
      bench: bench,
      fileBadge: (nodeId) => FilesCardBadge(nodeId: nodeId),
    );
  }
}
