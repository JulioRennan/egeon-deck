import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../commons/widgets/markdown_reader/markdown_reader.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_preview.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import '../../domain/errors/files_error.dart';
import '../cubit/files_cubit.dart';
import '../cubit/markdown_preview_cubit.dart';
import '../cubit/preview_review_cubit.dart';
import 'file_status_bar.dart';
import 'files_rows.dart';
import 'preview_comment_box.dart';
import 'preview_review_bar.dart';

/// A prévia de um markdown (decisão 98, artboard PreviewSpec): a trilha com
/// o número de comentários, a leitura na largura do painel com o marcador de
/// cada bloco à esquerda, o índice "Neste documento" à direita e, com comentário
/// juntado, a barra de vidro da revisão no pé.
class MarkdownPreview extends StatefulWidget {
  const MarkdownPreview({required this.path, super.key});

  final String path;

  @override
  State<MarkdownPreview> createState() => _MarkdownPreviewState();
}

class _MarkdownPreviewState extends State<MarkdownPreview> {
  StreamSubscription<FilesError>? _failures;

  @override
  void initState() {
    super.initState();
    _failures = context.read<PreviewReviewCubit>().failures.listen((error) {
      if (!mounted) return;
      showToast(
        context,
        tone: ToastTone.danger,
        title: 'A revisão não foi',
        description: switch (error) {
          FilesRefused(:final message) ||
          FilesConflict(:final message) => message,
          FilesOffline() => 'O app perdeu a conexão com o core.',
          FilesResync() => 'O core pediu o texto de novo.',
        },
      );
    });
    _author(context.read<MarkdownPreviewCubit>().state);
    _bench(context.read<FilesCubit>().state);
  }

  void _bench(FilesState state) {
    if (state.board case final board?) {
      context.read<PreviewReviewCubit>().bench(board.agents);
    }
  }

  @override
  void dispose() {
    unawaited(_failures?.cancel());
    super.dispose();
  }

  void _author(MarkdownPreviewState state) {
    if (state is PreviewShown) {
      context.read<PreviewReviewCubit>().author(state.last?.node);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = context.select(
      (PreviewReviewCubit r) => r.state.pending.length,
    );
    return BlocListener<FilesCubit, FilesState>(
      listenWhen: (a, b) => a.board != b.board,
      listener: (context, state) => _bench(state),
      child: BlocConsumer<MarkdownPreviewCubit, MarkdownPreviewState>(
        listener: (context, state) => _author(state),
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PreviewCrumb(path: widget.path, comments: pending),
            Expanded(
              child: switch (state) {
                PreviewLoading() => const SizedBox(),
                PreviewMissing() => _Message(
                  'O arquivo foi apagado.',
                  action: Button(
                    key: const ValueKey('preview-close-missing'),
                    label: 'Fechar a aba',
                    size: ButtonSize.sm,
                    onPressed: () => context.read<FilesCubit>().forget(
                      EditorTab.preview(widget.path),
                    ),
                  ),
                ),
                PreviewUnreadable() => const _Message(
                  'O arquivo não tem texto para mostrar.',
                ),
                final PreviewShown shown => _PreviewBody(
                  path: widget.path,
                  shown: shown,
                ),
              },
            ),
            const FileStatusBar(language: 'markdown'),
          ],
        ),
      ),
    );
  }
}

/// "docs › spec-checkout.md" e, à direita, "2 comentários" e o botão que
/// abre o próprio markdown no editor.
class _PreviewCrumb extends StatelessWidget {
  const _PreviewCrumb({required this.path, required this.comments});

  final String path;
  final int comments;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final parts = path.split('/');
    final style = EgeonType.caption.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w400,
    );
    return Container(
      height: EgeonEditorSize.crumb,
      padding: const EdgeInsets.only(left: EgeonSpace.s4, right: EgeonSpace.s3),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        children: [
          for (final dir in parts.take(parts.length - 1)) ...[
            Text(dir, style: style),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: EgIcon(
                EgIcons.chevronRight,
                size: EgeonEditorSize.iconXs,
                color: c.textMuted,
              ),
            ),
          ],
          Text(parts.last, style: style.copyWith(color: c.textPrimary)),
          const Spacer(),
          if (comments > 0)
            Padding(
              padding: const EdgeInsets.only(right: EgeonSpace.s2),
              child: Text(
                comments == 1 ? '1 comentário' : '$comments comentários',
                key: const ValueKey('preview-comments'),
                style: style,
              ),
            ),
          IconButton(
            key: const ValueKey('preview-source'),
            icon: EgIcons.external,
            tooltip: 'Abrir o markdown no editor',
            compact: true,
            onPressed: () => context.read<FilesCubit>().open(path),
          ),
        ],
      ),
    );
  }
}

/// O leitor do markdown com a revisão por cima: os comentários juntados como
/// realces e selos, a caixa de comentário embaixo do bloco e a barra no pé.
/// Aberto por um agente (`openedBy`), o leitor segue a escrita dele
/// (decisão 100).
class _PreviewBody extends StatefulWidget {
  const _PreviewBody({required this.path, required this.shown});

  final String path;
  final PreviewShown shown;

  @override
  State<_PreviewBody> createState() => _PreviewBodyState();
}

class _PreviewBodyState extends State<_PreviewBody> {
  final _reader = MarkdownReaderController();

  String get path => widget.path;
  PreviewShown get shown => widget.shown;

  @override
  void initState() {
    super.initState();
    _reader.follow = _openedByAgent(context.read<FilesCubit>());
  }

  @override
  void dispose() {
    _reader.dispose();
    super.dispose();
  }

  bool _openedByAgent(FilesCubit files) =>
      files.openerOf(EditorTab.preview(path)) != null;

  String _sectionOf(int block) =>
      shown.document.sectionOf(block)?.title ?? path.split('/').last;

  /// O comentário sobre o bloco [index] inteiro: o marcador e o "Responder".
  void _commentBlock(PreviewReviewCubit review, int index) {
    final b = shown.blocks[index];
    review.start(
      ReviewDraft(
        section: _sectionOf(index),
        from: b.from,
        to: b.to,
        // O bloco inteiro: as linhas bastam, sem trecho à parte.
        excerpt: '',
        lastBlock: index,
        marks: {index: (start: 0, end: b.block.plain.length)},
      ),
    );
  }

  /// O comentário sobre o que se selecionou.
  void _commentSelection(PreviewReviewCubit review, MarkdownSelection s) {
    final blocks = shown.blocks;
    review.start(
      ReviewDraft(
        section: _sectionOf(s.first),
        from: blocks[s.first].from,
        to: blocks[s.last].to,
        excerpt: s.text,
        lastBlock: s.last,
        marks: s.marks,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cubit = context.read<PreviewReviewCubit>();
    final review = context.watch<PreviewReviewCubit>().state;
    final draft = switch (review) {
      ReviewWriting(:final draft) => draft,
      ReviewSending(:final draft) => draft,
      ReviewIdle() => null,
    };
    final agent = review.agent;
    final tint = agent == null ? c.accent : agentColor(c, agent);
    final blocks = shown.blocks;
    final reader = MarkdownReader(
      document: shown.document,
      controller: _reader,
      marks: [
        // O trecho é do bloco onde foi feito: se o arquivo mudou e o bloco
        // já não cobre as linhas do comentário, ele não pinta texto alheio.
        for (final comment in review.pending)
          for (final MapEntry(key: i, value: range) in comment.marks.entries)
            if (i < blocks.length &&
                comment.from <= blocks[i].to &&
                comment.to >= blocks[i].from)
              ReaderMark(id: comment, block: i, range: range, tint: tint),
        if (draft != null)
          for (final MapEntry(key: i, value: range) in draft.marks.entries)
            ReaderMark.draft(block: i, range: range),
      ],
      badgeOf: (i) {
        final b = blocks[i];
        final ending = review.endingIn(b.from, b.to);
        if (ending.isNotEmpty) {
          return ReaderNumbers(
            [for (final (n, _) in ending) n],
            ids: [for (final (_, c) in ending) c],
          );
        }
        return review.sentIn(b.from, b.to) ? const ReaderDone() : null;
      },
      belowOf: (context, i) => draft == null || draft.lastBlock != i
          ? null
          : Padding(
              padding: const EdgeInsets.only(
                top: EgeonSpace.s1,
                bottom: EgeonPreviewSize.blockGap,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: EgeonPreviewSize.commentWidth,
                  ),
                  child: PreviewCommentBox(
                    key: ValueKey('comment-${draft.from}-${draft.to}'),
                    draft: draft,
                    state: review,
                  ),
                ),
              ),
            ),
      onSelect: (selection) => _commentSelection(cubit, selection),
      onMarkTap: (mark) => cubit.reopen(mark.id! as ReviewComment),
      onNumber: (n) => cubit.reopen(review.pending[n - 1]),
      onBlock: agent == null ? null : (i) => _commentBlock(cubit, i),
    );
    return BlocListener<FilesCubit, FilesState>(
      listener: (context, _) =>
          _reader.follow = _openedByAgent(context.read<FilesCubit>()),
      child: Stack(
        children: [
          reader,
          if (review.pending.isNotEmpty && agent != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: EgeonSpace.s5,
              child: Center(
                child: PreviewReviewBar(
                  state: review,
                  onShow: (comment) {
                    cubit.reopen(comment);
                    final draft = ReviewDraft.reopening(comment);
                    _reader.showBlock(draft.lastBlock);
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      spacing: EgeonSpace.s3,
      children: [
        Text(
          text,
          textAlign: TextAlign.center,
          style: EgeonType.small.copyWith(color: context.eg.textSecondary),
        ),
        ?action,
      ],
    ),
  );
}
