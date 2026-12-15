import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/bench_identity.dart';
import '../../../../core/domain/entities/view_mode.dart';
import '../../../../core/domain/entities/workbench.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../canvas/presentation/page/node_status_dot.dart';
import '../../../chat/presentation/page/chat_page.dart';
import '../../../chat/presentation/widgets/chat_file_links.dart';
import '../../../files/presentation/page/files_mode_page.dart';
import '../../../files/presentation/page/files_split.dart';
import '../../../files/presentation/widgets/files_card_badge.dart';
import '../../../files/presentation/widgets/files_side_button.dart';
import '../../../files/presentation/widgets/files_step_chip.dart';
import '../../../node/agent/presentation/widgets/agent_traits.dart';
import '../../../node/agent/presentation/widgets/node_form.dart';
import '../../../skills/presentation/page/skills_scope.dart';
import '../../../skills/presentation/widgets/agent_skills_button.dart';
import '../../../skills/presentation/widgets/bench_skills_chat_panel.dart';
import '../cubit/shell_cubit.dart';
import '../widgets/bench_rail.dart';
import '../widgets/home_content.dart';
import '../widgets/root_layout.dart';
import '../widgets/terminal_dock.dart';
import '../widgets/workbench_canvas.dart';
import 'home_shell_page.dart';

/// Os passos `±`/leitura do chat (no chat e nos cards ACP) ganham o chip do
/// arquivo, que abre no editor ao lado (decisão 94).
Widget _fileLinks(Widget child) => ChatFileLinks(
  chip: (node, path, {required edit}) =>
      FilesStepChip(node: node, path: path, edit: edit),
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
            : FilesSplit(child: _fileLinks(_BenchCanvas(bench: bench))),
        files: (context, bench) => FilesModePage(
          leftInset: RootLayout.canvasInset + BenchRail.width + RootLayout.gap,
          panel: (editors) => TerminalDock(child: editors),
        ),
        chat: (context, bench, column) => SkillsScope(
          workbenchId: bench.id,
          child: FilesSplit(
            child: _fileLinks(
              ChatPage(
                workbenchId: bench.id,
                skills: _chatSkills(context, bench),
                filesButton: const FilesSideButton(),
                panel: ({required child, agent, shownAbove}) => TerminalDock(
                  follow: agent,
                  shownAbove: shownAbove,
                  child: child,
                ),
                colorName: bench.color,
                column: column,
                traitsFor: (nodeId) =>
                    AgentTraits(workbenchId: bench.id, nodeId: nodeId),
                onEditAgent: (nodeId) => unawaited(
                  showNodeForm(
                    context,
                    workbenchId: bench.id,
                    nodeId: nodeId,
                    root: bench.path,
                  ),
                ),
                // Ainda não há como pôr um nó em foco no canvas de fora dele: só
                // troca o modo.
                onShowCanvas: () =>
                    context.read<ShellCubit>().setView(ViewMode.canvas),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// As skills no chat (decisão 93): o botão do agente no privado, o botão e
  /// o painel da bancada na Geral. "Abrir biblioteca" troca para o canvas.
  ChatSkills _chatSkills(BuildContext context, Workbench bench) {
    final color = bench.color == null
        ? null
        : BenchIdentity.of(bench.color).color(context.eg);
    void canvas() => context.read<ShellCubit>().setView(ViewMode.canvas);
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
      benchButton: ({required open, required onToggle}) =>
          BenchSkillsChatButton(open: open, onToggle: onToggle),
      benchPanel: ({required onClose, required detail, required onDetail}) =>
          BenchSkillsChatPanel(
            benchName: bench.name,
            benchColor: color,
            onClose: onClose,
            onShowCanvas: canvas,
            detail: detail,
            onDetail: onDetail,
            agentStatus: status,
          ),
    );
  }
}

/// O recuo da barra é lido aqui, no `build` deste widget: no construtor do
/// canvas o `context` é de quem chama, e o `select` fora do build dele estoura.
class _BenchCanvas extends StatelessWidget {
  const _BenchCanvas({required this.bench});

  final Workbench bench;

  @override
  Widget build(BuildContext context) {
    final collapsed = context.select((ShellCubit shell) => shell.collapsed);
    return WorkbenchCanvas(
      bench: bench,
      // A barra flutuante cobre a esquerda do canvas; enquadrar desconta, e
      // recolher a barra reenquadra.
      sidebarInset: RootLayout.floatingInset(
        collapsed: collapsed,
        beside: false,
      ),
      filesButton: const FilesSideButton(toolbar: true),
      fileBadge: (nodeId) => FilesCardBadge(nodeId: nodeId),
    );
  }
}
