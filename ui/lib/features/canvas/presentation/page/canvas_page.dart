import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../../domain/entities/canvas_card.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_component.dart';
import 'package:egeon_client/features/canvas/domain/entities/canvas_probe.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';
import '../cubit/canvas_arrivals_cubit.dart';
import '../cubit/canvas_commands.dart';
import '../cubit/canvas_cubit.dart';
import '../cubit/canvas_motion_cubit.dart';
import '../cubit/canvas_tool_cubit.dart';
import '../widgets/canvas_bench_actions.dart';
import '../widgets/canvas_surface.dart';

/// O canvas de uma bancada. O cubit nasce aqui, preso à bancada: trocar de
/// bancada troca a [key] e o cubit antigo fecha a assinatura.
///
/// Só compõe: o que cada card mostra vem de [bodyBuilder], para o canvas não
/// conhecer terminal, web nem fila.
class CanvasPage extends StatelessWidget {
  const CanvasPage({
    required this.workbenchId,
    required this.bodyBuilder,
    this.accessoryBuilder,
    this.cardDecorator,
    this.components,
    this.benchName = '',
    this.benchColor,
    this.onPickColor,
    this.onConfigureTerminal,
    this.onConfigureTerminalAt,
    this.benchActions,
    this.infoBar,
    this.onRequestConfigure,
    this.onEditLimit,
    this.onRequestClose,
    this.onRetry,
    this.onCopyPath,
    this.onOpenFolder,
    this.onOpenInEditor,
    this.onRequestWorktree,
    this.onAutoName,
    this.probes,
    this.nativeCapture,
    this.commands,
    this.sidebarInset = 0,
    super.key,
  });

  final String workbenchId;
  final CardBodyBuilder bodyBuilder;
  final CardAccessoryBuilder? accessoryBuilder;

  /// O que envolve cada card (as skills: soltar e destacar).
  final CardDecorator? cardDecorator;

  /// Os componentes salvos, pedidos quando o menu do Terminal abre.
  final Future<List<CanvasComponent>> Function()? components;

  /// A cor da bancada (nome gravado) e quem a troca: o botão de cor da barra.
  final String benchName;
  final String? benchColor;
  final ValueChanged<String>? onPickColor;

  /// "Configurar novo agente…", com o que está à vista no canvas.
  final ValueChanged<Rect>? onConfigureTerminal;

  /// Terminal solto sem componente: o formulário para aquele lugar.
  final ValueChanged<TerminalSpot>? onConfigureTerminalAt;

  /// Os botões de template e worktree da barra.
  final CanvasBenchActions? benchActions;

  /// A faixa informativa sob a barra de ações (ADR-085): quem compõe a tela a
  /// monta, para o canvas não conhecer a bancada.
  final Widget? infoBar;

  /// O lápis do card de terminal.
  final ValueChanged<CanvasCard>? onRequestConfigure;
  final ValueChanged<EdgeLink>? onEditLimit;
  final ValueChanged<CanvasCard>? onRequestClose;

  /// "Tentar agora" / "Cancelar tentativa" no status de um agente.
  final void Function(CanvasCard card, {required bool now})? onRetry;

  /// O caminho da pasta de um terminal, para a área de transferência.
  final ValueChanged<CanvasCard>? onCopyPath;

  /// "Abrir no Finder" de um terminal.
  final ValueChanged<CanvasCard>? onOpenFolder;
  final ValueChanged<CanvasCard>? onOpenInEditor;

  /// "Nova worktree para este terminal…" de um shell ou agente.
  final ValueChanged<CanvasCard>? onRequestWorktree;

  /// "Nomear automaticamente" de um agente.
  final ValueChanged<CanvasCard>? onAutoName;

  /// Os comandos do menu da casca: ferramentas e zoom.
  final CanvasCommands? commands;

  /// O quanto da esquerda a barra lateral flutuante cobre (enquadrar desconta).
  final double sidebarInset;

  /// Onde o canvas se registra para `/geometry` e `/shot`.
  final CanvasProbeRegistry? probes;

  /// A captura da página nativa de um card (web).
  final Future<Uint8List?> Function(String cardId)? nativeCapture;

  @override
  Widget build(BuildContext context) {
    // Um cubit por assunto: o que a mão faz no canvas, a ferramenta armada, o
    // realce de quem chegou e o movimento (o realce de uma ligação convive com
    // o zoom).
    return MultiBlocProvider(
      key: ValueKey(workbenchId),
      providers: [
        BlocProvider(create: (_) => inject<CanvasCubit>(workbenchId)),
        BlocProvider(create: (_) => inject<CanvasToolCubit>(workbenchId)),
        BlocProvider(create: (_) => inject<CanvasArrivalsCubit>()),
        BlocProvider(
          create: (context) =>
              inject<CanvasMotionCubit>(context.read<CanvasCubit>().motion),
        ),
      ],
      child: CanvasSurface(
        bodyBuilder: bodyBuilder,
        accessoryBuilder: accessoryBuilder,
        cardDecorator: cardDecorator,
        components: components,
        benchName: benchName,
        benchColor: benchColor,
        onPickColor: onPickColor,
        onConfigureTerminal: onConfigureTerminal,
        onConfigureTerminalAt: onConfigureTerminalAt,
        benchActions: benchActions,
        infoBar: infoBar,
        onRequestConfigure: onRequestConfigure,
        onEditLimit: onEditLimit,
        onRequestClose: onRequestClose,
        onRetry: onRetry,
        onCopyPath: onCopyPath,
        onOpenFolder: onOpenFolder,
        onOpenInEditor: onOpenInEditor,
        onRequestWorktree: onRequestWorktree,
        onAutoName: onAutoName,
        probes: probes,
        commands: commands,
        sidebarInset: sidebarInset,
        nativeCapture: nativeCapture,
      ),
    );
  }
}
