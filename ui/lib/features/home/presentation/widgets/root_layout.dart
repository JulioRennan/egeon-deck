import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'app_corner.dart';
import 'bench_rail.dart';
import 'top_bar.dart';

/// A raiz (decisões 102 e 148): a faixa de cima e, embaixo à esquerda, o menu
/// lateral, aberto ([column]) ou recolhido ([rail]), nunca os dois. Recolhido,
/// cabe ao lado dele um painel: a biblioteca ou as skills ([side]). Tudo
/// empurra as bancadas.
class RootLayout extends StatelessWidget {
  const RootLayout({
    required this.header,
    required this.body,
    required this.rail,
    required this.column,
    required this.collapsed,
    this.headerHeight = TopBar.height,
    this.side,
    this.corner,
    super.key,
  });

  final Widget header;
  final double headerHeight;
  final Widget body;
  final Widget rail;

  /// O painel da biblioteca ou o de skills; nulo, fechado.
  final Widget? side;

  /// O botão do app, fixo no pé do menu, aberto ou recolhido.
  final Widget? corner;

  /// O menu aberto.
  final Widget column;

  /// O menu está recolhido: só o trilho.
  final bool collapsed;

  /// O menor tamanho de janela que o app aceita (o `contentMinSize` do runner
  /// macOS repete estes números). Mudou aqui, mude em
  /// `macos/Runner/MainFlutterWindow.swift`.
  static const minWindow = Size(1000, 600);

  /// A coluna do menu recolhido.
  static const railColumn = 60.0;

  /// A coluna do menu aberto, e o respiro dos lados.
  static const sidebarColumn = 288.0;
  static const _sidebarInset = 10.0;

  /// O respiro das teclas dentro da coluna.
  static const canvasInset = (railColumn - BenchRail.width) / 2;

  /// O que o menu deixa livre no pé para o [corner].
  static const _underCorner = AppCorner.height + 10 + _cornerGap;
  static const _cornerGap = 6.0;

  /// A largura que o menu ocupa agora.
  static double leftColumn({required bool collapsed}) =>
      collapsed ? railColumn : sidebarColumn;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: context.eg.obsidian,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(height: headerHeight, child: header),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (collapsed)
                    SizedBox(
                      key: const ValueKey('rail'),
                      width: railColumn,
                      child: Padding(
                        padding: EdgeInsets.only(
                          top: EgeonSpace.s1,
                          bottom: corner == null ? EgeonSpace.s1 : _underCorner,
                        ),
                        child: rail,
                      ),
                    )
                  else
                    SizedBox(
                      width: sidebarColumn,
                      child: Padding(
                        key: const ValueKey('sidebar-column'),
                        padding: EdgeInsets.fromLTRB(
                          _sidebarInset,
                          EgeonSpace.s1,
                          _sidebarInset,
                          corner == null ? EgeonSpace.s3 : _underCorner,
                        ),
                        child: column,
                      ),
                    ),
                  if (side case final side?)
                    Padding(
                      key: const ValueKey('side-column'),
                      padding: const EdgeInsets.only(
                        top: EgeonSpace.s1,
                        bottom: EgeonSpace.s3,
                        right: EgeonSpace.s1,
                      ),
                      child: side,
                    ),
                  Expanded(key: const ValueKey('shell'), child: body),
                ],
              ),
              if (corner case final corner?)
                Positioned(
                  left: collapsed
                      ? (railColumn - AppCorner.height) / 2
                      : _sidebarInset,
                  width: collapsed
                      ? AppCorner.height
                      : sidebarColumn - 2 * _sidebarInset,
                  bottom: 10,
                  child: DecoratedBox(
                    position: DecorationPosition.foreground,
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: context.eg.lineSubtle),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.only(top: _cornerGap),
                      child: corner,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
