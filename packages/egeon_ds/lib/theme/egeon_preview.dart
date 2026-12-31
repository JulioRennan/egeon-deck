import 'package:flutter/painting.dart';

import 'egeon_colors.dart';
import 'egeon_tokens.dart';
import 'egeon_type.dart';

/// O tipo da prévia de markdown (decisão 98, artboard PreviewSpec): a leitura
/// de documento, maior que a prosa do chat.
abstract final class EgeonPreviewType {
  static const h1 = TextStyle(
    fontFamily: EgeonType.sans,
    fontFamilyFallback: EgeonType.sansFallback,
    fontSize: 26.0,
    height: 34 / 26,
    fontWeight: FontWeight.w600,
  );

  static const h2 = TextStyle(
    fontFamily: EgeonType.sans,
    fontFamilyFallback: EgeonType.sansFallback,
    fontSize: 18.0,
    height: 26 / 18,
    fontWeight: FontWeight.w600,
  );

  static const h3 = TextStyle(
    fontFamily: EgeonType.sans,
    fontFamilyFallback: EgeonType.sansFallback,
    fontSize: 15.0,
    height: 24 / 15,
    fontWeight: FontWeight.w600,
  );

  static const body = TextStyle(
    fontFamily: EgeonType.sans,
    fontFamilyFallback: EgeonType.sansFallback,
    fontSize: 14.0,
    height: 24 / 14,
    fontWeight: FontWeight.w400,
  );

  /// Na mão (decisão 152): o corpo de 16, com os títulos acompanhando; o do
  /// documento é o mesmo.
  static final touchBody = body.copyWith(fontSize: 16, height: 26 / 16);
  static final touchH2 = h2.copyWith(fontSize: 19, height: 28 / 19);
  static final touchH3 = h3.copyWith(fontSize: 17, height: 26 / 17);
}

/// As medidas da prévia: a coluna de leitura, o índice à direita, o
/// marcador de cada bloco à esquerda e a barra da web.
abstract final class EgeonPreviewSize {
  /// A leitura usa a largura do painel; o índice só entra se sobrar a ela
  /// ao menos isto.
  static const double readMin = 480.0;
  static const EdgeInsets readPadding = EdgeInsets.fromLTRB(56, 28, 40, 120);

  /// Na mão: a margem, o vão entre os itens de uma lista, o código no meio do
  /// texto e a coluna mais larga de uma tabela, que rola para o lado.
  static const EdgeInsets touchPadding = EdgeInsets.fromLTRB(20, 20, 20, 48);
  static const double touchItemGap = 6.0;

  /// O selo de um comentário na margem, e o respiro entre o trecho comentado
  /// e o que sobe de baixo.
  static const double touchMarker = 18.0;
  static const double touchHeld = 16.0;
  static const double touchCode = 14.0;
  static const double touchColumn = 240.0;

  /// O índice "Neste documento": a coluna, o respiro (20 em cima e à
  /// direita), o lugar da marca da seção da leitura e o recuo por nível.
  static const double toc = 232.0;
  static const EdgeInsets tocPadding = EdgeInsets.fromLTRB(
    EgeonSpace.s3,
    EgeonSpace.s5,
    EgeonSpace.s5,
    EgeonSpace.s5,
  );
  static const double tocMark = EgeonSpace.s3;
  static const double tocIndent = EgeonSpace.s3;

  /// O índice segue a leitura com folga, como o da Wikipédia: a seção atual
  /// pode andar entre 35% e 65% da altura visível dele sem rolar; saindo,
  /// ele a põe no centro.
  static const double tocFollowTop = 0.35;
  static const double tocFollowBottom = 0.65;
  static const double tocFollowAnchor = 0.5;

  /// Seguindo a escrita (decisão 100): o bloco que mudou já está à vista se
  /// cai nos primeiros 80% da altura; senão, sobe a 20% do topo.
  static const double followBand = 0.8;
  static const double followAnchor = 0.2;

  /// O trecho que acabou de chegar sobe esta distância ao entrar; o fundo
  /// de destaque dele passa um pouco do texto para os lados e para cima e
  /// para baixo.
  static const double arrivalRise = 6.0;
  static const EdgeInsets arrivalBleed = EdgeInsets.symmetric(
    horizontal: EgeonSpace.s2,
    vertical: EgeonSpace.s1,
  );

  /// O marcador (20) a 30 da coluna de texto.
  static const double marker = 20.0;
  static const double markerOffset = 30.0;

  /// O vão antes de um título de seção e depois dele.
  static const double sectionGap = 28.0;
  static const double headingGap = 10.0;
  static const double blockGap = 12.0;

  /// A caixa de comentário: a largura dela (a leitura agora é o painel
  /// inteiro) e as linhas do campo, de 3 a 8.
  static const double commentWidth = 480.0;

  /// Até onde o mouse anda entre apertar e soltar sobre um trecho comentado e
  /// ainda conta como clique (reabre o comentário); dali em diante, arrasto.
  static const double markClickSlop = 4.0;

  /// A faixa do comentário, na coluna do marcador, entre o selo e o texto:
  /// a espessura, o vão depois do selo e o passo entre duas que correm
  /// juntas.
  static const double rail = 3.0;
  static const double railGap = 2.0;
  static const double railStep = 4.0;

  /// A lista dos comentários que abre do contador da barra de revisão: a
  /// largura e a altura até onde cresce antes de rolar.
  static const double reviewList = 440.0;
  static const double reviewListMax = 300.0;
  static const int commentRows = 3;
  static const int commentMaxRows = 8;

  /// A barra da prévia web, o pé do console e o raio da moldura.
  static const double webBar = 44.0;
  static const double webFoot = 30.0;
  static const double webFrameRadius = 8.0;
  static const double webUrlField = 28.0;

  /// As larguras de "tablet" e "celular".
  static const double tablet = 768.0;
  static const double phone = 390.0;
}

/// As cores da prévia, dos tokens do Graphite: o corpo um tom abaixo do
/// título e o fundo do trecho comentado.
extension EgeonPreviewColors on EgeonColors {
  Color get previewBody => synText;
  Color get previewMark => accent.withValues(alpha: 0.2);

  /// O fundo do trecho que o agente acabou de escrever, antes de sumir.
  Color get previewArrival => accent.withValues(alpha: 0.2);

  /// O trecho selecionado enquanto a caixa de comentário está aberta.
  TextStyle get previewDraft => TextStyle(backgroundColor: previewMark);

  /// O trecho de um comentário juntado à revisão: fundo no azul da seleção,
  /// forte o bastante para achar de longe, mais forte com o mouse nele ou no
  /// selo, e sublinhado.
  TextStyle previewPending({required bool hot}) => TextStyle(
    backgroundColor: accent.withValues(alpha: hot ? 0.42 : 0.28),
    decoration: TextDecoration.underline,
    decorationColor: accent.withValues(alpha: 0.9),
    decorationThickness: 1.5,
  );

  /// Na mão, o trecho juntado fica na cor de quem o recebe.
  TextStyle previewPendingTouch(Color tint) =>
      TextStyle(backgroundColor: tint.withValues(alpha: 0.24));

  /// A faixa de um comentário, do primeiro ao último bloco dele, ao lado do
  /// selo: mais forte com o mouse nele.
  Color previewRail({required bool hot}) =>
      accent.withValues(alpha: hot ? 1 : 0.7);

  /// Os alertas do GitHub: a cor do texto e o fundo.
  (Color, Color) get alertNote => (running, runningSoft);
  (Color, Color) get alertTip => (success, successSoft);
  (Color, Color) get alertImportant => (idIris, idIris.withValues(alpha: 0.08));
  (Color, Color) get alertWarning => (attention, attentionSoft);
  (Color, Color) get alertCaution => (danger, dangerSoft);
  (Color, Color) get alertQuestion =>
      (attention, attention.withValues(alpha: 0.08));

  /// O rótulo do elemento escolhido na prévia web e o contorno dele.
  Color get pickLabel => running;
  Color get pickLabelText => onPrimary;
  Color get pickVeil => running.withValues(alpha: 0.12);
}

/// A cor em CSS (`rgba(…)`), para o script que desenha dentro da página.
String cssColor(Color color) {
  int byte(double v) => (v * 255).round().clamp(0, 255);
  final a = color.a.toStringAsFixed(3);
  return 'rgba(${byte(color.r)}, ${byte(color.g)}, ${byte(color.b)}, $a)';
}
