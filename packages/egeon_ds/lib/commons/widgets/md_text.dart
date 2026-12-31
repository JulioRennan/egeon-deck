import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_preview.dart';
import '../../theme/egeon_type.dart';

import 'package:egeon_client/commons/utils/markdown.dart';

/// O texto da resposta do chat: sans 14/22 em `textPrimary`.
TextStyle mdBase(EgeonColors c) => EgeonType.body.copyWith(
  fontSize: 14,
  height: 22 / 14,
  color: c.textPrimary,
  decoration: TextDecoration.none,
);

/// O texto comum de um trecho, quando quem desenha quer pintar algo nele (os
/// nomes dos agentes no chat).
typedef MdPlainSpans = List<InlineSpan> Function(String text, TextStyle base);

/// Um pedaço realçado de um bloco, pelo texto dele ([MdBlock.plain]): o
/// estilo que se soma ao do trecho e, se houver, o clique e o hover dele (o
/// comentário juntado na prévia).
///
/// O clique não vira reconhecedor no texto: ele perde para a seleção quando
/// o mouse anda 2 px entre apertar e soltar, o que o clique de verdade faz.
/// Quem mostra o texto acha o trecho pelo hit test ([MdHighlightSpan]) e
/// chama [onTap].
class MdHighlight {
  const MdHighlight(this.mark, {required this.style, this.onTap, this.onHover});

  final MdMark mark;
  final TextStyle style;
  final VoidCallback? onTap;
  final ValueChanged<bool>? onHover;
}

/// O texto de um [MdHighlight] clicável: o hit test no ponto do clique o
/// devolve.
class MdHighlightSpan extends TextSpan {
  const MdHighlightSpan({
    required this.highlight,
    super.text,
    super.style,
    super.mouseCursor,
    super.onEnter,
    super.onExit,
  });

  final MdHighlight highlight;
}

/// Os trechos de um bloco de prosa como texto com estilo. O link mostra o
/// rótulo e leva a URL no clique, que quem usa decide ([onLink]). O código
/// inline (`.ic`) é mono sobre um véu claro. [highlights] pintam pedaços (o
/// trecho comentado na prévia); onde dois se cruzam, vale o último.
List<InlineSpan> mdSpans(
  List<MdSpan> spans, {
  required TextStyle base,
  required EgeonColors colors,
  double codeSize = 13,
  ValueChanged<String>? onLink,
  MdPlainSpans? plain,
  List<MdHighlight> highlights = const [],
}) {
  final out = <InlineSpan>[];
  var at = 0;
  for (final span in spans) {
    final style = switch (span) {
      MdText() => base,
      MdBold() => base.copyWith(fontWeight: FontWeight.w600),
      MdItalic() => base.copyWith(fontStyle: FontStyle.italic),
      MdCode() => base.copyWith(
        fontFamily: EgeonType.mono,
        fontFamilyFallback: EgeonType.monoFallback,
        fontSize: codeSize,
        // O fundo do trecho é pintado por cima do realce da seleção: sólido,
        // ele o esconde. Translúcido, o realce aparece por baixo.
        backgroundColor: EgeonColors.overlay6,
      ),
      MdLink() => base.copyWith(
        color: colors.accent,
        decoration: TextDecoration.underline,
        decorationColor: colors.accent,
      ),
    };
    final recognizer = switch (span) {
      MdLink(:final url) when onLink != null =>
        TapGestureRecognizer()..onTap = () => onLink(url),
      _ => null,
    };
    final cursor = span is MdLink ? SystemMouseCursors.click : null;
    final text = span.plain;
    final start = at;
    at += text.length;
    final touching = [
      for (final h in highlights)
        if (h.mark.start < at &&
            h.mark.end > start &&
            h.mark.start < h.mark.end)
          h,
    ];
    if (touching.isNotEmpty) {
      final cuts = <int>{
        0,
        text.length,
        for (final h in touching) ...[
          (h.mark.start - start).clamp(0, text.length),
          (h.mark.end - start).clamp(0, text.length),
        ],
      }.toList()..sort();
      for (var k = 0; k + 1 < cuts.length; k++) {
        final (from, to) = (cuts[k], cuts[k + 1]);
        if (from == to) continue;
        final over = touching
            .where(
              (h) => h.mark.start - start <= from && h.mark.end - start >= to,
            )
            .lastOrNull;
        final onHover = over?.onHover;
        final piece = text.substring(from, to);
        final merged = over == null ? style : style.merge(over.style);
        out.add(
          over != null && over.onTap != null
              ? MdHighlightSpan(
                  highlight: over,
                  text: piece,
                  style: merged,
                  mouseCursor: SystemMouseCursors.click,
                  onEnter: onHover == null ? null : (_) => onHover(true),
                  onExit: onHover == null ? null : (_) => onHover(false),
                )
              : TextSpan(
                  text: piece,
                  style: merged,
                  recognizer: recognizer,
                  mouseCursor: cursor,
                  onEnter: onHover == null ? null : (_) => onHover(true),
                  onExit: onHover == null ? null : (_) => onHover(false),
                ),
        );
      }
      continue;
    }
    if (span is MdText && plain != null) {
      out.add(TextSpan(children: plain(text, base)));
      continue;
    }
    out.add(
      TextSpan(
        text: text,
        style: style,
        recognizer: recognizer,
        mouseCursor: cursor,
      ),
    );
  }
  return out;
}

/// Como um conjunto de blocos se desenha: o texto, os títulos por nível e o
/// vão entre os blocos. O chat e a prévia de markdown (decisão 98) desenham
/// os mesmos blocos, cada um no seu tamanho.
class MdStyle {
  const MdStyle({
    required this.base,
    required this.headings,
    this.gap = 6,
    this.bodyColor,
    this.codeSize = 13,
    this.sideways = false,
  });

  /// A prosa da resposta do chat.
  factory MdStyle.chat(EgeonColors c) {
    final base = mdBase(c);
    TextStyle h(double size) =>
        base.copyWith(fontSize: size, fontWeight: FontWeight.w600);
    return MdStyle(base: base, headings: [h(18), h(16), h(15)]);
  }

  /// A leitura de documento da prévia: títulos 26/34 e 18/26, corpo 14/24.
  factory MdStyle.document(EgeonColors c) {
    final title = c.textPrimary;
    return MdStyle(
      base: EgeonPreviewType.body.copyWith(
        color: c.previewBody,
        decoration: TextDecoration.none,
      ),
      headings: [
        EgeonPreviewType.h1.copyWith(color: title),
        EgeonPreviewType.h2.copyWith(color: title),
        EgeonPreviewType.h3.copyWith(color: title),
      ],
      gap: EgeonPreviewSize.blockGap,
      bodyColor: c.previewBody,
    );
  }

  /// O documento na tela do celular: 16/26, e o que não cabe rola para o lado.
  factory MdStyle.touch(EgeonColors c) {
    final desk = MdStyle.document(c);
    final title = c.textPrimary;
    return MdStyle(
      base: EgeonPreviewType.touchBody.merge(
        TextStyle(color: c.previewBody, decoration: TextDecoration.none),
      ),
      headings: [
        desk.headings.first,
        EgeonPreviewType.touchH2.copyWith(color: title),
        EgeonPreviewType.touchH3.copyWith(color: title),
      ],
      gap: desk.gap,
      bodyColor: desk.bodyColor,
      codeSize: EgeonPreviewSize.touchCode,
      sideways: true,
    );
  }

  final TextStyle base;

  /// O estilo do título de nível 1, 2 e 3; os mais fundos usam o último.
  final List<TextStyle> headings;
  final double gap;
  final Color? bodyColor;

  /// O tamanho do código no meio do texto.
  final double codeSize;

  /// O bloco de código e a tabela rolam para o lado em vez de quebrar a linha:
  /// na largura de um celular, quebrados eles não se leem.
  final bool sideways;

  /// Este estilo dentro de uma citação.
  MdStyle quoted(EgeonColors c) => MdStyle(
    base: base.copyWith(color: c.textSecondary),
    headings: headings,
    gap: gap,
    codeSize: codeSize,
    sideways: sideways,
  );

  TextStyle heading(int level) =>
      headings[math.min(math.max(level, 1), headings.length) - 1];
}

/// Um bloco de prosa no estilo [style]. [plain] pinta o texto comum (os
/// nomes dos agentes no chat); [highlights] realçam pedaços; [alertAction] vai no
/// fim de um alerta (o "Responder" da pergunta aberta na prévia).
class MdBlockView extends StatelessWidget {
  const MdBlockView({
    required this.block,
    required this.style,
    this.onLink,
    this.plain,
    this.highlights = const [],
    this.alertAction,
    super.key,
  });

  final MdBlock block;
  final MdStyle style;
  final ValueChanged<String>? onLink;
  final MdPlainSpans? plain;
  final List<MdHighlight> highlights;
  final Widget? Function(MdAlert alert)? alertAction;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final base = style.base;
    Widget text(List<MdSpan> spans, {TextStyle? textStyle, Widget? trailing}) =>
        Text.rich(
          TextSpan(
            children: [
              ...mdSpans(
                spans,
                base: textStyle ?? base,
                colors: c,
                codeSize: style.codeSize,
                onLink: onLink,
                plain: plain,
                highlights: highlights,
              ),
              if (trailing != null)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: trailing,
                  ),
                ),
            ],
          ),
        );
    Widget item(String marker, List<MdSpan> spans, int depth) => Padding(
      padding: EdgeInsets.only(left: depth * 16.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 8),
            child: Text(marker, style: base),
          ),
          Expanded(child: text(spans)),
        ],
      ),
    );
    Widget inner(
      List<MdBlock> blocks, {
      Widget? trailing,
      MdStyle? innerStyle,
    }) {
      final style = innerStyle ?? this.style;
      if (blocks.length == 1 && blocks.single is MdParagraph) {
        return text(
          (blocks.single as MdParagraph).spans,
          textStyle: style.base,
          trailing: trailing,
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, b) in blocks.indexed)
            Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : style.gap),
              child: MdBlockView(
                block: b,
                style: style,
                onLink: onLink,
                plain: plain,
              ),
            ),
          ?trailing,
        ],
      );
    }

    return switch (block) {
      MdParagraph(:final spans) => text(spans),
      MdHeading(:final level, :final spans) => text(
        spans,
        textStyle: style.heading(level),
      ),
      MdBullet(:final spans, :final depth) => item('•', spans, depth),
      MdNumbered(:final spans, :final depth) => Padding(
        padding: EdgeInsets.only(left: depth * 16.0),
        child: text(spans),
      ),
      MdCodeBlock(:final text) => CodeBox(code: text, sideways: style.sideways),
      MdTable(:final header, :final rows) => MdTableView(
        header: header,
        rows: rows,
        sideways: style.sideways,
        cell: (spans, {required bool head}) => text(
          spans,
          textStyle: head ? base.copyWith(fontWeight: FontWeight.w600) : null,
        ),
      ),
      MdQuote(:final blocks) => Container(
        padding: const EdgeInsets.only(left: 12),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: c.lineStrong, width: 2)),
        ),
        child: inner(blocks, innerStyle: style.quoted(c)),
      ),
      final MdAlert alert => MdAlertBox(
        alert: alert,
        child: inner(alert.blocks, trailing: alertAction?.call(alert)),
      ),
      MdRule() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Container(height: 1, color: c.lineSubtle),
      ),
    };
  }
}

/// A caixa de um alerta do GitHub: o fundo na cor do tipo e o rótulo dele.
/// A pergunta aberta (decisão 98) leva o ponto laranja com o halo, sem
/// rótulo, como no artboard PreviewSpec.
class MdAlertBox extends StatelessWidget {
  const MdAlertBox({required this.alert, required this.child, super.key});

  final MdAlert alert;
  final Widget child;

  static String label(MdAlertKind kind) => switch (kind) {
    MdAlertKind.note => 'Nota',
    MdAlertKind.tip => 'Dica',
    MdAlertKind.important => 'Importante',
    MdAlertKind.warning => 'Atenção',
    MdAlertKind.caution => 'Cuidado',
    MdAlertKind.question => 'Pergunta aberta',
  };

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final (fg, bg) = switch (alert.kind) {
      MdAlertKind.note => c.alertNote,
      MdAlertKind.tip => c.alertTip,
      MdAlertKind.important => c.alertImportant,
      MdAlertKind.warning => c.alertWarning,
      MdAlertKind.caution => c.alertCaution,
      MdAlertKind.question => c.alertQuestion,
    };
    final question = alert.kind == MdAlertKind.question;
    return Container(
      key: ValueKey('md-alert-${alert.kind.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: question
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: fg,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: fg.withValues(alpha: 0.14),
                        spreadRadius: 4,
                      ),
                    ],
                  ),
                ),
                Expanded(child: child),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 4,
              children: [
                Text(
                  label(alert.kind),
                  style: EgeonType.caption.copyWith(color: fg),
                ),
                child,
              ],
            ),
    );
  }
}

/// A prosa de uma resposta: os blocos um embaixo do outro.
class MdColumn extends StatelessWidget {
  const MdColumn({
    required this.blocks,
    this.onLink,
    this.plain,
    this.style,
    super.key,
  });

  final List<MdBlock> blocks;
  final ValueChanged<String>? onLink;

  /// O texto comum de cada trecho (os nomes dos agentes no chat).
  final MdPlainSpans? plain;

  /// Nulo é a prosa do chat.
  final MdStyle? style;

  @override
  Widget build(BuildContext context) {
    final style = this.style ?? MdStyle.chat(context.eg);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (i, b) in blocks.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : style.gap),
            child: MdBlockView(
              block: b,
              style: style,
              onLink: onLink,
              plain: plain,
            ),
          ),
      ],
    );
  }
}

/// A tabela: fio de 6% em volta e entre as linhas, cabeçalho em `steel` e
/// negrito. As colunas dividem a largura pelo conteúdo, e o texto longo quebra
/// na célula em vez de empurrar a bolha. Com [sideways], cada coluna fica do
/// tamanho do que diz, e a tabela que passar da largura rola para o lado.
class MdTableView extends StatelessWidget {
  const MdTableView({
    required this.header,
    required this.rows,
    required this.cell,
    this.sideways = false,
    super.key,
  });

  final List<List<MdSpan>> header;
  final List<List<List<MdSpan>>> rows;
  final Widget Function(List<MdSpan> spans, {required bool head}) cell;
  final bool sideways;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget pad(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: child,
    );
    final table = ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Table(
        key: const ValueKey('md-table'),
        defaultColumnWidth: sideways
            ? const MinColumnWidth(
                IntrinsicColumnWidth(),
                FixedColumnWidth(EgeonPreviewSize.touchColumn),
              )
            : const IntrinsicColumnWidth(flex: 1),
        border: TableBorder(
          top: BorderSide(color: c.lineSubtle),
          bottom: BorderSide(color: c.lineSubtle),
          left: BorderSide(color: c.lineSubtle),
          right: BorderSide(color: c.lineSubtle),
          horizontalInside: BorderSide(color: c.lineSubtle),
          verticalInside: BorderSide(color: c.lineSubtle),
          borderRadius: BorderRadius.circular(8),
        ),
        children: [
          TableRow(
            decoration: BoxDecoration(color: c.steel),
            children: [for (final h in header) pad(cell(h, head: true))],
          ),
          for (final row in rows)
            TableRow(
              children: [for (final r in row) pad(cell(r, head: false))],
            ),
        ],
      ),
    );
    if (!sideways) return table;
    return LayoutBuilder(
      builder: (context, room) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: room.maxWidth),
          child: table,
        ),
      ),
    );
  }
}

/// Código na sua caixa (`obsidian`, fio de 6%, raio 12, mono 13/20). Uma
/// caixa que abre com "$ " é uma sessão de comando e se pinta como a v3: o
/// `$` em `accent`, o andamento em `textMuted`, o que passou em `success` e o
/// que falhou em `danger`. [spans] é o código já colorido por quem sabe (o
/// chat, pelos trechos do core). Com [sideways], a linha comprida rola para o
/// lado em vez de quebrar.
class CodeBox extends StatelessWidget {
  const CodeBox({
    required this.code,
    this.spans,
    this.sideways = false,
    super.key,
  });

  final String code;
  final List<InlineSpan>? spans;
  final bool sideways;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    const inset = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
    final text = Text.rich(
      TextSpan(
        children:
            spans ??
            (isShellSession(code)
                ? shellSession(code, c)
                : [TextSpan(text: code)]),
      ),
      softWrap: !sideways,
      style: EgeonType.code.copyWith(
        height: 20 / 13,
        color: c.termFg,
        decoration: TextDecoration.none,
      ),
    );
    return Container(
      width: double.infinity,
      padding: sideways ? null : inset,
      decoration: BoxDecoration(
        color: c.obsidian,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.lineSubtle),
      ),
      // A margem rola junto: a linha comprida passa até a borda da caixa.
      child: sideways
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: inset,
              child: text,
            )
          : text,
    );
  }
}

/// A caixa abre com "$ ": o que o agente rodou e o que o terminal respondeu.
bool isShellSession(String code) => code.startsWith(r'$ ');

final _passed = RegExp(
  r'(all tests passed|passed!|\bok\b|\bpassed\b|success|done|✓)',
  caseSensitive: false,
);
final _failed = RegExp(
  r'(failed|\berror\b|exception|✗|\[E\])',
  caseSensitive: false,
);

/// Uma sessão de comando em trechos: o prompt, o andamento esmaecido, o
/// resultado verde ou vermelho. É só pintura sobre o texto que veio: nada é
/// dito além do que a saída escreveu.
List<InlineSpan> shellSession(String code, EgeonColors c) {
  final lines = code.replaceAll(RegExp(r'\n$'), '').split('\n');
  return [
    for (final (i, line) in lines.indexed) ...[
      if (line.startsWith(r'$ ')) ...[
        TextSpan(
          text: r'$',
          style: TextStyle(color: c.accent),
        ),
        TextSpan(text: line.substring(1)),
      ] else
        TextSpan(
          text: line,
          style: TextStyle(
            color: _failed.hasMatch(line)
                ? c.danger
                : _passed.hasMatch(line)
                ? c.success
                : c.textMuted,
          ),
        ),
      if (i < lines.length - 1) const TextSpan(text: '\n'),
    ],
  ];
}
