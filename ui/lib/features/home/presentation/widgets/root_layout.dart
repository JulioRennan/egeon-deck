import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'bench_drawer.dart';
import 'bench_rail.dart';
import 'top_bar.dart';
import 'workbench_shell.dart';

/// A raiz: a faixa de cima e, embaixo, a bancada. No canvas (decisão 64) o
/// conteúdo vai de borda a borda e o trilho e a gaveta flutuam DENTRO dele, a
/// 12 da faixa e da borda; a gaveta abre ao lado do trilho, também por cima
/// do canvas. No chat o
/// trilho fica fora da moldura e a gaveta abre ao LADO do conteúdo (ali
/// sobreposição é mensagem coberta). Não há fixar: a gaveta só abre e fecha.
class RootLayout extends StatelessWidget {
  const RootLayout({
    required this.shell,
    required this.rail,
    required this.drawer,
    required this.collapsed,
    required this.beside,
    super.key,
  });

  /// Monta a bancada, já sabendo onde a moldura começa.
  final Widget Function(double frameLeft) shell;
  final Widget rail;

  /// A gaveta; cuida sozinha de aparecer ou não.
  final Widget drawer;

  /// A gaveta está fechada.
  final bool collapsed;

  /// O conteúdo na tela fica ao lado da gaveta, e não por baixo dela (o chat).
  final bool beside;

  /// O vão entre a gaveta e a moldura que ela empurra.
  static const gap = EgeonSpace.s3;

  /// O menor tamanho de janela que o app aceita (o `contentMinSize` do runner
  /// macOS repete estes números): com a gaveta aberta ao lado no chat ainda cabem a coluna de
  /// participantes e uma conversa legível. Mudou aqui, mude em
  /// `macos/Runner/MainFlutterWindow.swift`.
  static const minWindow = Size(1000, 600);
  static const top = TopBar.height + WorkbenchShell.gapTop;

  /// O respiro do trilho e da gaveta dentro do canvas: da faixa e da borda.
  static const canvasInset = EgeonSpace.s3;

  /// Onde a gaveta começa no canvas: ao lado do trilho, com o mesmo vão.
  static const canvasDrawerLeft = canvasInset + BenchRail.width + gap;

  /// O do pé da gaveta no canvas: a altura do composer, que fica a 24.
  static const canvasBottom = EgeonSpace.s6;

  /// Onde a moldura começa agora: no canvas, na borda; no chat, depois do
  /// trilho, e da gaveta se ela abre.
  static double frameLeft({required bool collapsed, required bool beside}) {
    if (!beside) return 0;
    return WorkbenchShell.frameLeft + (collapsed ? 0 : BenchDrawer.width + gap);
  }

  /// Quanto da borda esquerda do canvas o trilho ou a gaveta cobrem agora. O
  /// enquadramento de nós desconta isto, lido na hora porque abrir e fechar
  /// muda o número; no chat nada flutua por cima.
  static double floatingInset({required bool collapsed, required bool beside}) {
    if (beside) return 0;
    final rail = canvasInset + BenchRail.width + gap;
    return collapsed ? rail : rail + BenchDrawer.width + gap;
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.eg.obsidian,
      child: Stack(
        children: [
          Positioned.fill(
            key: const ValueKey('shell'),
            child: shell(frameLeft(collapsed: collapsed, beside: beside)),
          ),
          if (beside) ...[
            // O trilho recua sozinho: a faixa toda até a moldura é dele (hover).
            Positioned(
              key: const ValueKey('rail'),
              left: 0,
              top: top,
              bottom: WorkbenchShell.gapBottom,
              width: WorkbenchShell.frameLeft,
              child: rail,
            ),
            Positioned(
              key: const ValueKey('drawer'),
              left: WorkbenchShell.frameLeft,
              top: top,
              bottom: WorkbenchShell.gapBottom,
              width: BenchDrawer.width,
              child: drawer,
            ),
          ] else ...[
            // Só a coluna das teclas: o resto é canvas, e o canvas é dele.
            Positioned(
              key: const ValueKey('rail'),
              left: 0,
              top: TopBar.height + canvasInset,
              bottom: canvasBottom,
              width: canvasInset + BenchRail.width,
              child: rail,
            ),
            Positioned(
              key: const ValueKey('drawer'),
              left: canvasDrawerLeft,
              top: TopBar.height + canvasInset,
              bottom: canvasBottom,
              width: BenchDrawer.width,
              child: drawer,
            ),
          ],
        ],
      ),
    );
  }
}
