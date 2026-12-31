import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoTextMagnifier, cupertinoTextSelectionHandleControls;
import 'package:egeon_client/commons/utils/markdown.dart' show MdSourceBlock;
import 'package:egeon_client/core/domain/entities/message_quote.dart';
import 'package:egeon_client/core/domain/repository/preview_reviews.dart';
import 'package:egeon_ds/commons/widgets/eg/toast.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../chat/presentation/widgets/people.dart';
import '../cubit/review_cubit.dart';
import 'passage_panel.dart';
import 'review_bar.dart';

/// O documento em texto corrido, com os comentários dele (decisão 163):
/// segurar escolhe um trecho, e o que fazer com ele sobe de baixo.
class ProseView extends StatefulWidget {
  const ProseView({
    required this.document,
    required this.reader,
    required this.padding,
    required this.barInset,
    required this.onCite,
    required this.onTalk,
    super.key,
  });

  final MarkdownDocument document;
  final MarkdownReaderController reader;
  final EdgeInsets padding;

  /// O que a barra da revisão deixa livre à direita e embaixo.
  final EdgeInsets barInset;
  final ValueChanged<MessageQuote> onCite;
  final ValueChanged<String> onTalk;

  @override
  State<ProseView> createState() => _ProseViewState();
}

class _ProseViewState extends State<ProseView> {
  late final _review = context.read<ReviewCubit>();

  /// O que a barra da revisão cobre do fim do texto.
  static const _bar = 68.0;

  static final _magnifier = TextMagnifierConfiguration(
    magnifierBuilder: (context, controller, info) =>
        CupertinoTextMagnifier(controller: controller, magnifierInfo: info),
  );

  @override
  void initState() {
    super.initState();
    // As alças não voltam com a tela; sem elas, não há trecho escolhido.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _review.unchoose();
    });
  }

  String _sectionOf(int block) =>
      widget.document.sectionOf(block)?.title ?? _review.path.split('/').last;

  void _chose(MarkdownSelection s) {
    final blocks = widget.document.blocks;
    final taken = _review.choose(
      ReviewComment(
        section: _sectionOf(s.first),
        from: blocks[s.first].from,
        to: blocks[s.last].to,
        excerpt: s.text,
        text: '',
        marks: s.marks,
      ),
    );
    if (!taken) widget.reader.clearSelection();
  }

  /// O "Responder" de uma pergunta: o bloco inteiro.
  void _answer(int block) {
    final b = widget.document.blocks[block];
    _review.open(
      ReviewComment(
        section: _sectionOf(block),
        from: b.from,
        to: b.to,
        excerpt: '',
        text: '',
        marks: {block: (start: 0, end: b.block.plain.length)},
      ),
    );
  }

  void _show(ReviewComment comment) {
    final last = comment.marks.keys.fold(0, (a, b) => a > b ? a : b);
    widget.reader.showBlock(last);
    _review.open(comment);
  }

  void _tell(String title) {
    if (mounted) showToast(context, title: title, tone: ToastTone.success);
  }

  void _cite() {
    final quote = _review.quote;
    if (quote == null) return;
    _review.drop();
    widget.onCite(quote);
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<ReviewCubit, ReviewState>(
    listenWhen: (before, now) =>
        before is ReviewChoosing && now is! ReviewChoosing,
    listener: (_, _) => widget.reader.clearSelection(),
    builder: (context, state) {
      final panel = switch (state) {
        ReviewIdle() => null,
        ReviewChoosing(:final passage) => PassagePanel(passage, onCite: _cite),
        ReviewWriting(:final passage) => CommentPanel(
          state,
          onSent: _tell,
          key: ObjectKey(passage.id),
        ),
      };
      final bar = state is ReviewIdle && state.pending.isNotEmpty;
      return PopScope(
        canPop: panel == null,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _review.drop();
        },
        child: LayoutBuilder(
          builder: (context, box) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(child: _reader(context, state, bar: bar)),
                    if (bar)
                      Positioned(
                        left: 12,
                        right: widget.barInset.right,
                        bottom: widget.barInset.bottom,
                        child: ReviewBar(state, onShow: _show, onSent: _tell),
                      ),
                  ],
                ),
              ),
              if (panel != null)
                ConstrainedBox(
                  // Deitado, com o teclado aberto, o painel não cabe inteiro.
                  constraints: BoxConstraints(maxHeight: box.maxHeight),
                  child: SingleChildScrollView(reverse: true, child: panel),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _reader(BuildContext context, ReviewState state, {required bool bar}) {
    final agent = state.agent;
    final tint = agent == null
        ? context.eg.accent
        : People.colorOf(context, agent);
    final blocks = widget.document.blocks;
    final sent = sentBadges(
      widget.document,
      state.sent,
      tintOf: (agent) => People.colorOf(context, agent),
      nameOf: (agent) => People.nameOf(context, agent),
      onTalk: widget.onTalk,
      onDismiss: _review.dismiss,
    );
    return MarkdownReader(
      document: widget.document,
      controller: widget.reader,
      frame: ReaderFrame.touch(
        padding: bar
            ? widget.padding.copyWith(bottom: widget.padding.bottom + _bar)
            : widget.padding,
        handles: cupertinoTextSelectionHandleControls,
        magnifier: _magnifier,
      ),
      marks: [
        for (final comment in state.pending)
          for (final MapEntry(key: i, value: range) in comment.marks.entries)
            // O arquivo mudou e o bloco já é outro: não pinta texto alheio.
            if (i < blocks.length &&
                comment.from <= blocks[i].to &&
                comment.to >= blocks[i].from)
              ReaderMark(id: comment, block: i, range: range, tint: tint),
        if (state case ReviewWriting(:final passage))
          for (final MapEntry(key: i, value: range) in passage.marks.entries)
            if (i < blocks.length) ReaderMark.draft(block: i, range: range),
      ],
      badgeOf: (i) {
        final MdSourceBlock(:from, :to) = blocks[i];
        final starting = [
          for (final (n, comment) in state.pending.indexed)
            if (comment.from >= from && comment.from <= to) (n + 1, comment),
        ];
        if (starting.isNotEmpty) {
          return ReaderNumbers(
            [for (final (n, _) in starting) n],
            ids: [for (final (_, comment) in starting) comment],
          );
        }
        return sent[i];
      },
      onSelect: _chose,
      onUnselect: _review.unchoose,
      onMarkTap: (mark) => _review.open(mark.id! as ReviewComment),
      onNumber: (n) => _show(state.pending[n - 1]),
      onBlock: agent == null ? null : _answer,
    );
  }
}
