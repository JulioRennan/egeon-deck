import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'app_corner.dart';
import 'bench_rail.dart';
import 'top_bar.dart';

/// A raiz (decisão 102): a faixa de cima e, embaixo, o trilho de 60 sempre à
/// esquerda e, ao lado dele, no máximo um painel: a barra lateral aberta (a
/// coluna fixa do tipo chat, no fundo), a biblioteca ou as skills ([side]). O
/// painel empurra as bancadas.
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

  /// O botão do app no pé do trilho; com a barra lateral aberta, avança por
  /// baixo dela.
  final Widget? corner;

  /// A barra lateral aberta.
  final Widget column;

  /// A barra lateral está recolhida: só o trilho.
  final bool collapsed;

  /// O menor tamanho de janela que o app aceita (o `contentMinSize` do runner
  /// macOS repete estes números). Mudou aqui, mude em
  /// `macos/Runner/MainFlutterWindow.swift`.
  static const minWindow = Size(1000, 600);

  /// A coluna da barra de bancadas recolhida.
  static const railColumn = 60.0;

  /// A coluna da barra lateral aberta.
  static const sidebarColumn = 324.0;

  /// O respiro das teclas dentro da coluna.
  static const canvasInset = (railColumn - BenchRail.width) / 2;

  /// O que o trilho e a barra lateral deixam livre no pé para o [corner].
  static const _underCorner = AppCorner.height + 10 + EgeonSpace.s2;

  /// A largura que a barra lateral ocupa agora.
  static double leftColumn({required bool collapsed}) =>
      collapsed ? railColumn : railColumn + sidebarColumn;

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
                  ),
                  // A coluna do chat: no `obsidian`, sem caixa nem vidro.
                  if (!collapsed)
                    SizedBox(
                      width: sidebarColumn,
                      child: Padding(
                        key: const ValueKey('sidebar-column'),
                        padding: EdgeInsets.fromLTRB(
                          0,
                          EgeonSpace.s1,
                          EgeonSpace.s3,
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
                  left: (railColumn - AppCorner.height) / 2,
                  bottom: 10,
                  child: corner,
                ),
            ],
          ),
        ),
      ],
    ),
  );
}
