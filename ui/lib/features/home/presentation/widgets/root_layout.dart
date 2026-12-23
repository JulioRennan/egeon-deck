import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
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
    super.key,
  });

  final Widget header;
  final double headerHeight;
  final Widget body;
  final Widget rail;

  /// O painel da biblioteca ou o de skills; nulo, fechado.
  final Widget? side;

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
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: const ValueKey('rail'),
                width: railColumn,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s1),
                  child: rail,
                ),
              ),
              // A coluna do chat: no `obsidian`, sem caixa nem vidro.
              if (!collapsed)
                SizedBox(
                  width: sidebarColumn,
                  child: Padding(
                    key: const ValueKey('sidebar-column'),
                    padding: const EdgeInsets.fromLTRB(
                      0,
                      EgeonSpace.s1,
                      EgeonSpace.s3,
                      EgeonSpace.s3,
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
        ),
      ],
    ),
  );
}
