import 'package:flutter/widgets.dart';

import '../../../../commons/utils/markdown.dart';
import '../../domain/entities/chat_block.dart';
import 'md_text.dart';
import 'message_frame.dart';
import '../../../../theme/egeon_colors.dart';

/// A largura do texto de um bloco, medida uma vez: o bloco do core não muda,
/// uma versão nova é outro objeto.
final _widths = Expando<double>();

/// A largura do balão que só tem texto corrido, pelo texto mais largo dele;
/// nulo quando há lista, código, passos ou diff, que pedem a largura toda. As
/// linhas do balão são itens soltos da lista e não se medem entre si, por isso
/// a conta é feita antes de desenhar.
double? bubbleWidth(BuildContext context, Iterable<ChatBlock> bubble) {
  var widest = MessageFrame.minBubble;
  for (final block in bubble) {
    switch (block) {
      case HeaderBlock(quote: null):
        break;
      case ProseBlock(:final blocks)
          when blocks.every((b) => b is MdParagraph && !_hasCode(b)):
        final width = _widths[block] ??= _measure(context, blocks);
        if (width > widest) widest = width;
      default:
        return null;
    }
  }
  return widest < MessageFrame.maxBubble ? widest : null;
}

/// O código no meio da frase vai em mono, com respiro: não se mede como texto.
bool _hasCode(MdBlock block) =>
    block is MdParagraph && block.spans.any((s) => s is MdCode);

double _measure(BuildContext context, List<MdBlock> blocks) {
  final painter = TextPainter(
    text: TextSpan(
      // No peso do negrito, o mais largo: folga em vez de quebra.
      style: DefaultTextStyle.of(context).style
          .merge(mdBase(context.eg))
          .copyWith(fontWeight: FontWeight.w600),
      text: [
        for (final b in blocks)
          if (b is MdParagraph) b.spans.map((s) => s.plain).join(),
      ].join('\n'),
    ),
    textDirection: TextDirection.ltr,
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width.ceilToDouble() + 2 * MessageFrame.bubbleSide + 2;
}
