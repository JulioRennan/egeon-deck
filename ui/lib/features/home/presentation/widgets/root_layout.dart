import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'bench_drawer.dart';
import 'bench_rail.dart';
import 'top_bar.dart';

/// A raiz (decisão 102): a faixa de cima e, embaixo, a barra de bancadas
/// fixa de 60 à esquerda, sempre à vista, e as bancadas à direita. A gaveta
/// de todas as bancadas abre por cima do conteúdo, ao lado do trilho.
class RootLayout extends StatelessWidget {
  const RootLayout({
    required this.header,
    required this.body,
    required this.rail,
    required this.drawer,
    required this.collapsed,
    this.headerHeight = TopBar.height,
    super.key,
  });

  final Widget header;
  final double headerHeight;
  final Widget body;
  final Widget rail;

  /// A gaveta; cuida sozinha de aparecer ou não.
  final Widget drawer;

  /// A gaveta está fechada.
  final bool collapsed;

  /// O vão entre o trilho e a gaveta.
  static const gap = EgeonSpace.s3;

  /// O menor tamanho de janela que o app aceita (o `contentMinSize` do runner
  /// macOS repete estes números). Mudou aqui, mude em
  /// `macos/Runner/MainFlutterWindow.swift`.
  static const minWindow = Size(1000, 600);

  /// A coluna da barra de bancadas.
  static const railColumn = 60.0;

  /// O respiro das teclas dentro da coluna.
  static const canvasInset = (railColumn - BenchRail.width) / 2;

  /// Onde a gaveta começa: ao lado da coluna do trilho.
  static const canvasDrawerLeft = railColumn;

  /// O do pé da gaveta.
  static const canvasBottom = EgeonSpace.s6;

  /// Quanto da borda esquerda do canvas a gaveta cobre agora: o trilho tem
  /// coluna própria e só a gaveta aberta flutua por cima.
  static double floatingInset({required bool collapsed, bool beside = false}) =>
      collapsed ? 0 : BenchDrawer.width + gap;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.eg.obsidian,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: headerHeight, child: header),
        Expanded(
          child: Stack(
            children: [
              Positioned(
                key: const ValueKey('rail'),
                left: 0,
                top: EgeonSpace.s1,
                bottom: EgeonSpace.s1,
                width: railColumn,
                child: rail,
              ),
              Positioned(
                key: const ValueKey('shell'),
                left: railColumn,
                top: 0,
                right: 0,
                bottom: 0,
                child: body,
              ),
              Positioned(
                key: const ValueKey('drawer'),
                left: canvasDrawerLeft,
                top: EgeonSpace.s3,
                bottom: canvasBottom,
                width: BenchDrawer.width,
                child: drawer,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
