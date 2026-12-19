import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import 'bench_division.dart';
import 'bench_rail.dart';
import 'top_bar.dart';

/// A raiz (decisão 102): a faixa de cima e, embaixo, à esquerda, a barra
/// lateral e, à direita, as bancadas. Aberta, a barra lateral é a coluna fixa
/// do tipo chat, que empurra as bancadas; recolhida, o trilho de 60. As duas
/// numa caixa de canto redondo, como as divisões.
class RootLayout extends StatelessWidget {
  const RootLayout({
    required this.header,
    required this.body,
    required this.rail,
    required this.column,
    required this.collapsed,
    this.headerHeight = TopBar.height,
    super.key,
  });

  final Widget header;
  final double headerHeight;
  final Widget body;
  final Widget rail;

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

  /// O vão em volta da caixa da barra lateral, o mesmo das divisões.
  static const gap = 6.0;

  /// A largura que a barra lateral ocupa agora.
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
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                key: const ValueKey('rail'),
                width: leftColumn(collapsed: collapsed),
                child: collapsed
                    ? Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: EgeonSpace.s1,
                        ),
                        child: rail,
                      )
                    : Padding(
                        key: const ValueKey('sidebar-column'),
                        padding: const EdgeInsets.fromLTRB(gap, 0, gap, gap),
                        child: _Box(child: column),
                      ),
              ),
              Expanded(key: const ValueKey('shell'), child: body),
            ],
          ),
        ),
      ],
    ),
  );
}

/// A caixa de canto redondo da barra lateral aberta.
class _Box extends StatelessWidget {
  const _Box({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    const radius = BorderRadius.all(Radius.circular(DivisionFrame.radius));
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: radius,
        border: Border.all(color: c.line),
      ),
      child: ClipRRect(borderRadius: radius, child: child),
    );
  }
}
