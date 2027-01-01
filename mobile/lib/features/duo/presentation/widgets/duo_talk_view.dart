import 'dart:async';

import 'package:egeon_client/commons/utils/markdown.dart';
import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_client/features/duo/domain/duo_order.dart';
import 'package:egeon_client/features/duo/domain/duo_words.dart';
import 'package:egeon_client/features/duo/domain/entities/duo.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_board.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_job.dart';
import 'package:egeon_client/features/duo/domain/entities/duo_line.dart';
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../../../chat/presentation/widgets/composer.dart';
import '../../../chat/presentation/widgets/message_view.dart';
import '../duo_actions.dart';
import 'ask_buttons.dart';
import 'duo_face.dart';
import 'line_card.dart';

/// A conversa com o Duo: as falas, os cartões e, colado no campo, o que ele
/// espera de você.
class DuoTalkView extends StatelessWidget {
  const DuoTalkView({
    required this.duo,
    required this.board,
    required this.ask,
    required this.draft,
    required this.quotes,
    required this.onUncite,
    required this.onSent,
    required this.onJob,
    required this.onResult,
    required this.onLeaveAsk,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;

  /// A tarefa que espera você; nula, o campo é só para falar com ele.
  final DuoJob? ask;
  final TextEditingController draft;
  final List<MessageQuote> quotes;
  final ValueChanged<MessageQuote> onUncite;

  /// O que se citou já foi.
  final VoidCallback onSent;
  final ValueChanged<DuoJob> onJob;
  final ValueChanged<DuoJob> onResult;

  /// Falar de outra coisa enquanto a pergunta espera.
  final VoidCallback onLeaveAsk;

  Future<bool> _send(BuildContext context, String text) async {
    final job = ask;
    // "Para tudo" é uma ordem a ele, mesmo com uma pergunta no campo.
    final answers =
        job != null &&
        job.state == DuoJobState.asking &&
        quotes.isEmpty &&
        !isDuoStop(text);
    final went = await askDuo(
      context,
      (duos) => answers
          ? duos.answer(duo.id, job.id, text)
          : duos.say(duo.id, withQuotes(text, quotes)),
    );
    if (went) onSent();
    return went;
  }

  @override
  Widget build(BuildContext context) {
    final lines = duo.lines;
    final lastMine = lines.lastIndexWhere((l) => l.mine);
    final newest = {
      for (final (at, line) in lines.indexed) ?duoSubject(line): at,
    };
    final job = ask;
    return Column(
      children: [
        Expanded(
          child: lines.isEmpty && !duo.thinking
              ? Center(
                  child: SingleChildScrollView(
                    child: EmptyNote(
                      title: 'Pode falar',
                      text: 'Diga o que precisa e ${duo.name} cuida do resto.',
                      child: DuoStanding(duo, size: 108),
                    ),
                  ),
                )
              : ListView.builder(
                  key: const ValueKey('duo-lines'),
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                  itemCount: lines.length + 1,
                  itemBuilder: (context, i) {
                    if (i == 0) {
                      return duo.thinking
                          ? _Writing(duo)
                          : const SizedBox.shrink();
                    }
                    final at = lines.length - i;
                    final line = lines[at];
                    return Padding(
                      key: ValueKey('duo-line-${line.at}-$at'),
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _Line(
                        line: line,
                        duo: duo,
                        board: board,
                        answered: at < lastMine,
                        past: (newest[duoSubject(line)] ?? at) != at,
                        onJob: onJob,
                        onResult: onResult,
                      ),
                    );
                  },
                ),
        ),
        Composer(
          key: ValueKey('duo-composer-${duo.id}'),
          placeholder: job?.state == DuoJobState.asking
              ? 'Escreva a resposta'
              : 'Fale com ${duo.name}',
          options: false,
          draft: draft,
          quotes: quotes,
          onUncite: onUncite,
          onSend: (text) => _send(context, text),
          ask: job == null
              ? null
              : _Ask(
                  key: ValueKey('duo-ask-${job.id}'),
                  duo: duo,
                  job: job,
                  onResult: () => onResult(job),
                  onLeave: job.state == DuoJobState.asking ? onLeaveAsk : null,
                ),
        ),
      ],
    );
  }
}

/// O que se escolheu na prévia vai no texto: o Duo não abre arquivo, então ele
/// lê onde é e o que está escrito ali.
String withQuotes(String text, List<MessageQuote> quotes) => [
  for (final quote in quotes)
    switch (_seen(quote.snippet)) {
      '' => 'Sobre ${quote.chip}',
      final seen => 'Sobre ${quote.chip} (“$seen”)',
    },
  if (text.isNotEmpty) text,
].join('\n');

/// O que se lia no trecho, sem as marcas do HTML e curto.
String _seen(String? snippet) {
  if (snippet == null) return '';
  final start = snippet.indexOf('<');
  final html = start < 0 ? snippet : snippet.substring(start);
  final plain = html
      .replaceAll(RegExp('<[^>]*>'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  return plain.length > 160 ? '${plain.substring(0, 160)}…' : plain;
}

class _Writing extends StatelessWidget {
  const _Writing(this.duo);

  final Duo duo;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      children: [
        DuoFace(duo),
        const SizedBox(width: 12),
        const Spinner(size: 14),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Escrevendo para você',
            style: TouchType.hint.copyWith(color: context.eg.textSecondary),
          ),
        ),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line({
    required this.line,
    required this.duo,
    required this.board,
    required this.answered,
    required this.past,
    required this.onJob,
    required this.onResult,
  });

  final DuoLine line;
  final Duo duo;
  final DuoBoard board;
  final bool answered;
  final bool past;
  final ValueChanged<DuoJob> onJob;
  final ValueChanged<DuoJob> onResult;

  @override
  Widget build(BuildContext context) {
    final at = DateTime.fromMillisecondsSinceEpoch(line.at);
    if (line.mine) {
      final photos = line.images.length;
      return MyBubble(
        children: [
          // A foto mora no disco do computador: aqui se diz que ela foi.
          if (photos > 0)
            Text(
              photos == 1 ? '1 foto' : '$photos fotos',
              style: TouchType.small.copyWith(color: context.eg.onPrimary),
            ),
          if (line.text.isNotEmpty) Text(line.text, style: TouchType.body),
          Align(
            alignment: Alignment.centerRight,
            child: BubbleClock(at, color: context.eg.onPrimary),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line.text.isNotEmpty)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DuoFace(duo, still: true),
              const SizedBox(width: 10),
              Flexible(
                child: TheirBubble(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Prose([
                          for (final b in parseMarkdown(line.text)) b.block,
                        ]),
                        Align(
                          alignment: Alignment.centerRight,
                          child: BubbleClock(at),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        if (line.card case final card?)
          LineCard(
            duo: duo,
            board: board,
            card: card,
            answered: answered,
            past: past,
            onJob: onJob,
            onResult: onResult,
            top: line.text.isEmpty ? 0 : 14,
          ),
      ],
    );
  }
}

/// O que ele espera de você, colado no campo.
class _Ask extends StatelessWidget {
  const _Ask({
    required this.duo,
    required this.job,
    required this.onResult,
    required this.onLeave,
    super.key,
  });

  final Duo duo;
  final DuoJob job;
  final VoidCallback onResult;
  final VoidCallback? onLeave;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final asks = job.state == DuoJobState.asking;
    final line = [
      job.title,
      if (job.state == DuoJobState.ready && job.total > 0)
        jobWhy(job, duo, const DuoBoard()),
    ].join(', ');
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DuoFace(duo, size: 36, still: true),
              const SizedBox(width: 12),
              Expanded(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.3,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(askTitle(job), style: TouchType.strong),
                        Text(
                          line,
                          style: TouchType.small.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                        if (askWhy(job) case final why?)
                          Text(
                            why,
                            style: TouchType.small.copyWith(color: c.attention),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (onLeave case final leave?)
                TouchIcon(
                  EgIcons.x,
                  key: const ValueKey('duo-leave-ask'),
                  label: 'Falar de outra coisa',
                  size: 18,
                  onPressed: leave,
                ),
            ],
          ),
          if (!asks) AskButtons(duo: duo, job: job, onResult: onResult),
        ],
      ),
    );
  }
}
