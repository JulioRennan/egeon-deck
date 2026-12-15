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
