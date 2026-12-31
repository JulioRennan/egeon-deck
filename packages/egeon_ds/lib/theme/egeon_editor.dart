import 'package:flutter/painting.dart';

import 'egeon_colors.dart';
import 'egeon_type.dart';

/// As cores do editor de arquivos (decisão 94), derivadas dos tokens do
/// Graphite: a sintaxe é a `syn-*` do DS, a linha nova é a do diff e as letras
/// do git seguem as cores de mudança.
extension EgeonEditorColors on EgeonColors {
  /// O fundo da seleção no código: o mesmo do terminal.
  Color get editorSelection => termSelection;

  /// O número da linha; o da linha do cursor, mais claro.
  Color get editorGutter => textDisabled;
  Color get editorGutterActive => textSecondary;

  /// A linha que um agente acabou de escrever, na tela inteira.
  Color get editorNewLine => diffAddBg;

  /// As letras do `git status` na árvore e no ⌘P.
  Color get gitModified => synNumber;
  Color get gitAdded => diffAddFg;
  Color get gitDeleted => diffDelFg;
  Color get gitRenamed => synFunction;
  Color get gitConflict => danger;
}

/// O tipo do editor de arquivos: o código ao lado (13/20, o `code` do DS) e
/// na tela inteira (14/22), e o mono 11 das letras do git e dos contadores.
abstract final class EgeonEditorType {
  static const codeSide = EgeonType.code;

  static const codeFull = TextStyle(
    fontFamily: EgeonType.mono,
    fontFamilyFallback: EgeonType.monoFallback,
    fontSize: 14.0,
    height: 22 / 14,
    fontWeight: FontWeight.w400,
  );

  static const tag = TextStyle(
    fontFamily: EgeonType.mono,
    fontFamilyFallback: EgeonType.monoFallback,
    fontSize: 11.0,
    height: 1.2,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  /// O contador do trilho: mono 10.
  static const counter = TextStyle(
    fontFamily: EgeonType.mono,
    fontFamilyFallback: EgeonType.monoFallback,
    fontSize: 10.0,
    height: 1.2,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

/// As medidas do editor de arquivos (decisão 94), tiradas dos artboards
/// CanvasSplit, ChatSplit e FilesMode.
abstract final class EgeonEditorSize {
  /// O trilho de ícones à esquerda.
  static const double rail = 44.0;

  /// A faixa de abas de um grupo, a aba e a trilha do caminho.
  static const double tabBar = 36.0;
  static const double crumb = 36.0;

  /// A barra de status do pé.
  static const double statusBar = 28.0;

  /// A linha da árvore e das mudanças, o chip de arquivo e o botão da barra.
  static const double row = 28.0;

  /// O campo "Ir para arquivo" da lateral e o pé do ⌘P.
  static const double field = 34.0;

  /// A lateral: ao lado do canvas ou do chat, e na tela inteira.
  static const double sidebar = 248.0;
  static const double sidebarFull = 256.0;

  /// O painel do histórico, à direita na tela inteira.
  static const double history = 300.0;

  /// O divisor arrastável entre o painel e o resto, e a pega dele (2×32).
  static const double divider = 6.0;
  static const double grip = 32.0;

  /// Os mínimos ao arrastar o divisor: o editor e o que fica ao lado dele.
  static const double minEditor = 560.0;
  static const double minMain = 360.0;

  /// O painel do terminal embaixo do chat e dos arquivos: a altura de quando
  /// abre, a mínima e o mínimo que ele deixa em cima.
  static const double panel = 280.0;
  static const double panelMin = 120.0;
  static const double panelAbove = 200.0;

  /// A margem dos números de linha.
  static const double gutter = 60.0;

  /// O ⌘P: largura, distância do topo, campo, linha e a altura máxima da
  /// lista.
  static const double palette = 560.0;
  static const double paletteTop = 108.0;
  static const double paletteInput = 48.0;
  static const double paletteRow = 40.0;
  static const double paletteList = 420.0;

  /// O × da aba, o ponto de não salvo e a pastilha do card.
  static const double tabClose = 18.0;
  static const double unsavedDot = 6.0;
  static const double badge = 24.0;

  /// O ícone miúdo (×, arquivo nas pastilhas) e a coluna da letra do git.
  static const double iconXs = 12.0;
  static const double tag = 12.0;

  /// A pastilha do contador no trilho.
  static const double counter = 14.0;
}

/// As medidas da tela de diff (decisão 124): a lista de arquivos e a largura a
/// partir da qual ela cabe.
abstract final class ChangesSize {
  static const double list = 240.0;
  static const double withList = 760.0;
}

/// As medidas da linha de cabecinhas, da grade e do mini chat (decisão 123).
abstract final class BenchAgentsSize {
  /// A grade: colunas, a altura de cada agente e até onde ela cresce.
  static const int columns = 3;
  static const double cell = 84.0;
  static const double gridMax = 260.0;

  static const double head = 44.0;
  static const double ring = 40.0;
  static const double face = 32.0;

  /// Abaixo da faixa de abas e do caminho do arquivo.
  static const double top =
      EgeonEditorSize.tabBar + EgeonEditorSize.crumb + 8.0;
  static const double chat = 360.0;
  static const double chatHeight = 440.0;
  static const double header = 48.0;
  static const double headerFace = 24.0;
}
