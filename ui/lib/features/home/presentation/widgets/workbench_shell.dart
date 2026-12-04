import 'package:flutter/widgets.dart';

import '../../../../theme/egeon_tokens.dart';
import 'bench_frame.dart';

/// A bancada na janela: a faixa de cima de borda a borda e, embaixo, a moldura
/// com a cor da bancada em volta do conteúdo, as camadas fixas e as cortinas.
class WorkbenchShell extends StatelessWidget {
  const WorkbenchShell({
    required this.topBar,
    required this.content,
    this.colorName,
    this.lit = true,
    this.layers,
    this.curtains = const [],
    this.leftInset = frameLeft,
    this.frameless = false,
    this.bare = false,
    super.key,
  });

  /// Sem moldura nenhuma, nem fio nem fundo: o chat da v4 pinta a própria (a
  /// coluna no fundo e a conversa de canto arredondado com a cor da bancada).
  final bool bare;

  /// O conteúdo encosta na faixa de cima e nas bordas da janela, sem o painel
  /// de raio 16: o canvas na v4, com o trilho e a gaveta flutuando dentro dele.
  final bool frameless;

  final Widget topBar;
  final Widget content;

  /// As camadas fixas por cima do conteúdo (barra de ações, consumo, composer).
  final Widget? layers;
  final List<Widget> curtains;

  /// A cor da bancada na tela, como o core a grava.
  final String? colorName;

  /// Sem bancada, a moldura fica sem o brilho.
  final bool lit;

  /// Onde a moldura começa: depois do trilho de bancadas e, com a gaveta fixa,
  /// depois dela.
  final double leftInset;

  /// O respiro da moldura na v3: 12 abaixo da faixa, 24 à direita e embaixo, e
  /// à esquerda 84 (24 de margem, 44 do trilho e 16 de vão).
  static const gapTop = EgeonSpace.s3;
  static const gapRight = EgeonSpace.s6;
  static const gapBottom = EgeonSpace.s6;
  static const frameLeft = 84.0;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      topBar,
      Expanded(
        child: bare
            ? _layered()
            : Padding(
                padding: frameless
                    ? EdgeInsets.zero
                    : EdgeInsets.fromLTRB(
                        leftInset,
                        gapTop,
                        gapRight,
                        gapBottom,
                      ),
                child: BenchFrame(
                  colorName: colorName,
                  lit: lit,
                  flush: frameless,
                  child: _layered(),
                ),
              ),
      ),
    ],
  );

  Widget _layered() => Stack(
    children: [
      Positioned.fill(
        child: KeyedSubtree(
          key: const ValueKey('shell-content'),
          child: content,
        ),
      ),
      ?layers == null ? null : Positioned.fill(child: layers!),
      for (final curtain in curtains) Positioned.fill(child: curtain),
    ],
  );
}
