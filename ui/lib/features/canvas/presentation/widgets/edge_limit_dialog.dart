import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/form_dialog.dart';
import 'package:egeon_client/features/canvas/domain/entities/edge_link.dart';

/// O texto do limite: vazio é "sem limite", e o que não é número não muda
/// nada — interpretar lixo como "libera" seria o erro mais caro desse campo.
({bool valid, int? limit}) parseEdgeLimit(String typed) {
  final text = typed.trim();
  if (text.isEmpty) return (valid: true, limit: null);
  final number = int.tryParse(text);
  if (number == null) return (valid: false, limit: null);
  return (valid: true, limit: number < 1 ? 1 : number);
}

String edgeTitle(EdgeLink link) {
  if (link.isBidirectional) return '${link.a} ↔ ${link.b}';
  return link.aToB ? '${link.a} → ${link.b}' : '${link.b} → ${link.a}';
}

/// Pergunta o limite de uma ligação; nulo, cancelou ou não digitou número.
Future<({int? limit})?> askEdgeLimit(
  BuildContext context,
  EdgeLink link,
) async {
  final typed = await promptDialog(
    context,
    title: edgeTitle(link),
    message:
        'Quantas vezes esta ligação pode disparar numa mesma conversa. Num '
        'par ligado nos dois sentidos, é o número de idas e voltas.\n\n'
        'Vazio = sem limite.',
    confirmLabel: 'Salvar',
    initial: link.maxSends?.toString() ?? '',
    placeholder: 'sem limite',
    allowEmpty: true,
  );
  if (typed == null) return null;
  final parsed = parseEdgeLimit(typed);
  return parsed.valid ? (limit: parsed.limit) : null;
}
