import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/md_text.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

export 'package:egeon_ds/commons/utils/code_spans.dart';
export '../../../../commons/widgets/md_text.dart';

/// O texto com os nomes dos agentes da conversa na cor de cada um (a v3 pinta
/// "revisor" e "testes" no meio da frase). Só a palavra inteira conta. Vale
/// para a prosa e para as linhas de status ("consultando o papo…").
List<InlineSpan> mentionSpans(
  String text,
  TextStyle base,
  BuildContext context,
  Set<String> ids, {
  FontWeight weight = FontWeight.w500,
  bool named = true,
}) {
  if (ids.isEmpty) return [TextSpan(text: text, style: base)];
  final names = ids.toList()..sort((a, b) => b.length.compareTo(a.length));
  final pattern = RegExp(
    '(?<![\\w-])(${names.map(RegExp.escape).join('|')})(?![\\w-])',
  );
  final out = <InlineSpan>[];
  var at = 0;
  for (final m in pattern.allMatches(text)) {
    if (m.start > at) {
      out.add(TextSpan(text: text.substring(at, m.start), style: base));
    }
    out.add(
      TextSpan(
        text: named ? ChatPeople.nameOf(context, m.group(1)!) : m.group(0),
        style: base.copyWith(
          color: ChatPalette.ofId(context, m.group(1)!),
          fontWeight: weight,
        ),
      ),
    );
    at = m.end;
  }
  if (at < text.length) {
    out.add(TextSpan(text: text.substring(at), style: base));
  }
  return out;
}

/// Os nomes dos agentes [ids] pintados no texto comum da prosa ([MdColumn]). Só
/// a cor: "claude" no que alguém escreveu pode ser o CLI, e o texto é dele.
MdPlainSpans? mentionPainter(BuildContext context, Set<String> ids) =>
    ids.isEmpty
    ? null
    : (text, base) => mentionSpans(text, base, context, ids, named: false);
