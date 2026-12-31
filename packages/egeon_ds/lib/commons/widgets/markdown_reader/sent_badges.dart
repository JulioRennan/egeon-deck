import 'package:egeon_client/core/domain/repository/preview_reviews.dart';
import 'package:flutter/widgets.dart';

import 'markdown_reader.dart';

/// O sinal de cada bloco com pedido enviado (decisão 164), o mesmo na mesa e
/// na mão. Só fica enquanto importa: terminado, some sozinho.
Map<int, ReaderStatus> sentBadges(
  MarkdownDocument document,
  List<SentReview> sent, {
  required Color Function(String agent) tintOf,
  required ValueChanged<String>? onTalk,
  required ValueChanged<SentReview> onDismiss,
  String Function(String agent)? nameOf,
}) {
  final at = <int, List<SentReview>>{};
  for (final s in sent) {
    // A linha dele pode ter virado a vazia entre dois blocos.
    final block = document.blocks.lastIndexWhere((b) => b.from <= s.to);
    if (block >= 0) (at[block] ??= []).add(s);
  }
  return {
    for (final MapEntry(key: block, value: here) in at.entries)
      block: () {
        // Dois pedidos num bloco: o que mais pede você.
        final s = here.reduce(
          (a, b) => _urgency(b.progress) > _urgency(a.progress) ? b : a,
        );
        final name = nameOf?.call(s.agent) ?? s.agent;
        final talk = onTalk == null ? null : () => onTalk(s.agent);
        void dismiss() {
          for (final other in here) {
            if (other.progress == s.progress) onDismiss(other);
          }
        }

        return switch (s.progress) {
          ReviewProgress.sent => ReaderWorking(
            'Enviado a $name',
            tint: tintOf(s.agent),
            onPressed: talk,
          ),
          ReviewProgress.working => ReaderWorking(
            '$name está resolvendo',
            tint: tintOf(s.agent),
            onPressed: talk,
          ),
          ReviewProgress.needsYou => ReaderAsking(
            '$name precisa de você',
            onPressed: talk,
          ),
          ReviewProgress.failed => ReaderFailed(
            '$name parou no meio',
            onPressed: dismiss,
          ),
          ReviewProgress.done => ReaderDone('$name terminou', onSeen: dismiss),
        };
      }(),
  };
}

int _urgency(ReviewProgress progress) => switch (progress) {
  ReviewProgress.needsYou => 4,
  ReviewProgress.failed => 3,
  ReviewProgress.working => 2,
  ReviewProgress.sent => 1,
  ReviewProgress.done => 0,
};
