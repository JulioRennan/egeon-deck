import 'package:egeon_ds/theme/egeon_type.dart';
import 'package:flutter/painting.dart';

/// A escala de texto do celular. Um degrau acima da do computador: lê-se de mais
/// longe e toca-se com o dedo.
abstract final class TouchType {
  static TextStyle _sans(double size, double line, FontWeight weight) =>
      EgeonType.body.copyWith(
        fontSize: size,
        height: line / size,
        fontWeight: weight,
      );

  /// O título de uma aba.
  static final display = _sans(
    28,
    34,
    FontWeight.w600,
  ).copyWith(letterSpacing: -0.56);

  /// O nome na ficha de um agente, de um componente, de uma skill.
  static final hero = _sans(24, 30, FontWeight.w600);
  static final title = _sans(20, 26, FontWeight.w600);

  /// O título de uma gaveta.
  static final sheet = _sans(18, 24, FontWeight.w600);

  /// O título de uma tela aberta por cima.
  static final bar = _sans(17, 22, FontWeight.w600);
  static final name = _sans(16, 22, FontWeight.w600);

  /// O nome num cartão pequeno.
  static final strong = _sans(15, 20, FontWeight.w600);
  static final body = _sans(15, 22, FontWeight.w400);

  /// O que se digita numa linha. O zero é de
  /// propósito: sem ele o campo do Cupertino aperta as letras.
  static final input = _sans(
    16,
    22,
    FontWeight.w400,
  ).copyWith(letterSpacing: 0);
  static final button = _sans(15, 20, FontWeight.w500);
  static final label = _sans(14, 20, FontWeight.w500);
  static final section = _sans(14, 20, FontWeight.w600);
  static final hint = _sans(14, 20, FontWeight.w400);
  static final small = _sans(13, 18, FontWeight.w400);
  static final tiny = _sans(12, 16, FontWeight.w400);
  static final code = mono(13, 20);

  /// Sem [line], a entrelinha do corpo.
  static TextStyle mono(double size, [double? line]) => EgeonType.code.copyWith(
    fontSize: size,
    height: (line ?? 22) / size,
    fontFeatures: const [
      FontFeature.tabularFigures(),
      FontFeature.disable('liga'),
      FontFeature.disable('calt'),
    ],
  );
}
