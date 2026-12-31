import 'package:egeon_client/features/chat/domain/entities/chat_block.dart';
import 'package:flutter/widgets.dart';

import '../../theme/egeon_colors.dart';

/// A cor de cada tipo de trecho de código (`syn-*` do DS): o core classifica, e
/// aqui só se pinta pelo `kind`.
Color syntaxColor(EgeonColors c, String kind) => switch (kind) {
  'keyword' => c.synKeyword,
  'type' => c.synType,
  'string' => c.synString,
  'comment' => c.synComment,
  'number' => c.synNumber,
  'tag' => c.synTag,
  'attribute' => c.synConstant,
  _ => c.synText,
};

/// O código em trechos coloridos pelo core, uma lista por linha, para a
/// [CodeBox].
List<InlineSpan> codeTokenSpans(List<List<CodeToken>> lines, EgeonColors c) => [
  for (final (i, line) in lines.indexed) ...[
    for (final token in line)
      TextSpan(
        text: token.text,
        style: TextStyle(color: syntaxColor(c, token.kind)),
      ),
    if (i < lines.length - 1) const TextSpan(text: '\n'),
  ],
];
