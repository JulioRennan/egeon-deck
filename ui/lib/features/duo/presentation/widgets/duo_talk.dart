import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/markdown.dart';
import '../../../../commons/widgets/duo_avatar.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/md_text.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../domain/entities/duo.dart';
import '../../domain/entities/duo_board.dart';
import '../../domain/entities/duo_line.dart';
import '../cubit/duos_cubit.dart';
import 'duo_cards.dart';
import 'duo_composer.dart';
import 'duo_face.dart';
import 'duo_parts.dart';
import 'duo_voice.dart';
import 'duo_words.dart';

/// A conversa com o Duo: as falas com os cartões, ele no fim contando o que faz
/// agora e o campo.
class DuoTalk extends StatefulWidget {
  const DuoTalk({
    required this.duo,
    required this.board,
    required this.onBench,
    this.voice,
    super.key,
  });

  final Duo duo;
  final DuoBoard board;
  final ValueChanged<String> onBench;
  final DuoVoiceBuilder? voice;

  /// A coluna dos rostos: as falas e os cartões dele começam depois dela.
  static const gutter = 40.0;

  @override
  State<DuoTalk> createState() => _DuoTalkState();
}

class _DuoTalkState extends State<DuoTalk> {
  final _selection = FocusNode();

  @override
  void dispose() {
    _selection.dispose();
    super.dispose();
  }

  Widget _composer(DuosCubit duos, DuoVoice voice) => DuoComposer(
    key: ValueKey('duo-composer-${widget.duo.id}'),
    name: widget.duo.name,
    onSend: (text) => duos.say(widget.duo.id, text),
    voice: voice,
  );

  @override
  Widget build(BuildContext context) {
    final duo = widget.duo;
    final lines = duo.lines;
    final duos = context.read<DuosCubit>();
    final lastMine = lines.lastIndexWhere((l) => l.mine);
    // A última fala com cartão de cada tarefa, e a do quadro.
    final newest = {
      for (final (at, line) in lines.indexed) ?_subject(line): at,
    };
    return Column(
      children: [
        Expanded(
          child: SelectableRegion(
            selectionControls: emptyTextSelectionControls,
            focusNode: _selection,
            // De baixo para cima: a conversa nasce no fim e cresce para cima.
            child: ListView.builder(
              reverse: true,
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 8),
              itemCount: lines.length + 1,
              itemBuilder: (context, i) {
                if (i == 0) return _Now(duo: duo, board: widget.board);
                final at = lines.length - i;
                return Padding(
                  key: ValueKey('duo-line-${lines[at].at}-$at'),
                  padding: const EdgeInsets.only(bottom: 14),
                  child: _Line(
                    line: lines[at],
                    duo: duo,
                    board: widget.board,
                    answered: at < lastMine,
                    past: (newest[_subject(lines[at])] ?? at) != at,
                    onBench: widget.onBench,
                  ),
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
          child: switch (widget.voice) {
            null => _composer(duos, const DuoVoice()),
            final voice => voice(duo.id, (v) => _composer(duos, v)),
          },
        ),
      ],
    );
  }
}

/// Do que é o cartão desta fala: a tarefa, ou o quadro de todas. Nulo, sem
/// cartão ou de rotina, que não muda depois.
String? _subject(DuoLine line) => switch (line.card?.kind) {
  null || DuoCardKind.routine => null,
  DuoCardKind.status => '',
  _ => line.card?.job,
};

class _Line extends StatelessWidget {
  const _Line({
    required this.line,
    required this.duo,
    required this.board,
    required this.answered,
    required this.past,
    required this.onBench,
  });

  final DuoLine line;
  final Duo duo;
  final DuoBoard board;
  final bool answered;
  final bool past;
  final ValueChanged<String> onBench;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    if (line.mine) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: c.primary,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
          ),
          child: Text(line.text, style: duoText(context, color: c.onPrimary)),
        ),
      );
    }
    final duos = context.read<DuosCubit>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        if (line.text.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: EgeonSpace.s3,
                children: [
                  DuoAvatar(duo.profile.face, size: 28),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: MdColumn(
                        blocks: [
                          for (final b in parseMarkdown(line.text)) b.block,
                        ],
                        onLink: (url) => unawaited(duos.openLink(url)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (line.card case final card?)
          Padding(
            padding: const EdgeInsets.only(left: DuoTalk.gutter),
            child: DuoCardView(
              duo: duo,
              board: board,
              card: card,
              answered: answered,
              past: past,
              onBench: onBench,
            ),
          ),
      ],
    );
  }
}

/// Ele, no fim da conversa: o rosto grande contando o que faz agora.
class _Now extends StatelessWidget {
  const _Now({required this.duo, required this.board});

  final Duo duo;
  final DuoBoard board;

  @override
  Widget build(BuildContext context) {
    final (title, line) = duoNow(duo, board, DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (duo.thinking)
          Padding(
            padding: const EdgeInsets.only(left: DuoTalk.gutter, bottom: 10),
            child: Row(
              spacing: EgeonSpace.s2,
              children: [
                const Spinner(size: 12),
                Text('Escrevendo para você', style: duoSmall(context)),
              ],
            ),
          ),
        Semantics(
          container: true,
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 2),
            child: Row(
              spacing: 18,
              children: [
                DuoFace(duo, size: 92),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        key: const ValueKey('duo-now'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: duoText(context, strong: true),
                      ),
                      if (line.isNotEmpty)
                        Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: duoSmall(context),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
