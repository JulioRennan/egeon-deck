import 'package:flutter/widgets.dart';

import '../../../../commons/utils/markdown.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';
import 'chat_meta.dart';
import 'chat_people.dart';
import 'md_text.dart';
import 'message_frame.dart';

/// A largura do texto de um bloco, medida uma vez: o bloco do core não muda,
/// uma versão nova é outro objeto.
final _widths = Expando<double>();

/// A largura do balão pelo que há de mais largo nele; nulo quando há código,
/// tabela, passo aberto ou diff, que pedem a largura toda. As linhas do balão
/// são itens soltos da lista e não se medem entre si, por isso a conta é feita
/// antes de desenhar.
double? bubbleWidth(BuildContext context, Iterable<ChatBlock> bubble) {
  var widest = 0.0;
  for (final block in bubble) {
    final width = switch (block) {
      HeaderBlock(quote: null) => _header(context, block),
      ProseBlock(:final blocks) => _widths[block] ??= _prose(context, blocks),
      GroupBlock() => _widths[block] ??= _group(context, block),
      _ => double.infinity,
    };
    if (width > widest) widest = width;
  }
  final total = widest.ceilToDouble() + 2 * MessageFrame.bubbleSide + 2;
  if (total >= MessageFrame.maxBubble) return null;
  return total < MessageFrame.minBubble ? MessageFrame.minBubble : total;
}

double _header(BuildContext context, HeaderBlock b) {
  final meta = b.to != null
      ? 'para ${ChatPeople.nameOf(context, b.to!)}'
      : ChatPeople.of(context, b.from.id)?.description ?? '';
  return _line(
        context,
        ChatPeople.nameOf(context, b.from.id),
        speakerStyle(context.eg.textPrimary),
      ) +
      8 +
      _line(
        context,
        meta,
        EgeonType.caption.copyWith(
          letterSpacing: 0,
          fontWeight: FontWeight.w400,
        ),
      );
}

double _group(BuildContext context, GroupBlock b) {
  // O texto da capa, o vão e a seta.
  var widest = _line(context, b.summary, EgeonType.small) + 20;
  for (final f in b.files) {
    // O ícone, os vãos e o respiro do chip; o "aberto ao lado" corta o caminho
    // se faltar espaço.
    final width =
        _line(
          context,
          '${f.path}+${f.added}−${f.removed}',
          EgeonType.monoMeta,
        ) +
        64;
    if (width > widest) widest = width;
  }
  return b.summary.isEmpty ? double.infinity : widest;
}

double _prose(BuildContext context, List<MdBlock> blocks) {
  final style = MdStyle.chat(context.eg);
  var widest = 0.0;
  for (final block in blocks) {
    final width = switch (block) {
      MdParagraph(:final spans) => _spans(context, spans, style.base),
      MdHeading(:final spans, :final level) => _spans(
        context,
        spans,
        style.heading(level),
      ),
      // O marcador e os respiros dele.
      MdBullet(:final spans, :final depth) =>
        _spans(context, spans, style.base) + depth * 16 + 24,
      MdNumbered(:final spans, :final depth) =>
        _spans(context, spans, style.base) + depth * 16,
      _ => double.infinity,
    };
    if (width > widest) widest = width;
  }
  return widest;
}

double _spans(BuildContext context, List<MdSpan> spans, TextStyle base) =>
    _measure(
      context,
      TextSpan(
        children: [
          for (final span in spans)
            TextSpan(
              text: span.plain,
              style: span is MdCode
                  ? base.copyWith(
                      fontFamily: EgeonType.mono,
                      fontFamilyFallback: EgeonType.monoFallback,
                      fontSize: 13,
                    )
                  // No peso do negrito, o mais largo: folga em vez de quebra
                  // (o nome de um agente no meio da frase vai em negrito).
                  : base.copyWith(fontWeight: FontWeight.w600),
            ),
        ],
      ),
    );

double _line(BuildContext context, String text, TextStyle style) =>
    _measure(context, TextSpan(text: text, style: style));

double _measure(BuildContext context, TextSpan span) {
  final painter = TextPainter(
    text: TextSpan(style: DefaultTextStyle.of(context).style, children: [span]),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}
