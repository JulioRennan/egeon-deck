import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/diff_view.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/segmented_control.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/file_type_icon.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../core/domain/entities/message_quote.dart';
import '../../../../core/domain/repository/preview_reviews.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_preview.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../../preview/domain/errors/preview_error.dart';
import '../../../preview/presentation/cubit/preview_review_cubit.dart';
import '../../../preview/presentation/widgets/preview_comment_box.dart';
import '../../../preview/presentation/widgets/preview_review_bar.dart';
import '../../../preview/presentation/widgets/review_failure.dart';
import '../../../preview/presentation/widgets/review_notes.dart';
import '../../domain/entities/change_set.dart';
import '../../domain/entities/files_board.dart';
import '../cubit/changes_cubit.dart';
import '../cubit/files_cubit.dart';
import 'change_rows.dart';
import 'file_time.dart';
import 'files_rows.dart';
import 'files_actions.dart';

/// O diff no lugar dos editores (decisão 124), como o do GitHub: os arquivos à
/// esquerda e, à direita, um embaixo do outro. Esc volta aos editores.
class ChangesPanel extends StatefulWidget {
  const ChangesPanel({required this.state, super.key});

  final ChangesOpen state;

  @override
  State<ChangesPanel> createState() => _ChangesPanelState();
}

class _ChangesPanelState extends State<ChangesPanel> {
  var _mode = DiffMode.unified;

  /// Os já vistos: ficam recolhidos.
  final _seen = <String>{};

  /// O arquivo no alto da lista; a rolagem parte dele.
  String? _top;

  /// Escolher o mesmo arquivo de novo também leva a ele.
  var _jumps = 0;

  @override
  void initState() {
    super.initState();
    _top = widget.state.focus;
  }

  @override
  void didUpdateWidget(ChangesPanel old) {
    super.didUpdateWidget(old);
    // A releitura da pasta mantém a vista; só um pedido novo a leva.
    final state = widget.state;
    if (state is! ChangesLoading || identical(old.state, state)) return;
    _top = state.focus;
    if (!identical(old.state.view, state.view)) _seen.clear();
  }

  void _toggleSeen(String path) => setState(() {
    if (!_seen.remove(path)) _seen.add(path);
  });

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = widget.state;
    final changes = context.read<ChangesCubit>();
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): changes.dismiss,
      },
      child: Focus(
        autofocus: true,
        child: ColoredBox(
          key: const ValueKey('changes-view'),
          color: c.obsidian,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(
                state: state,
                mode: _mode,
                onMode: (m) => setState(() => _mode = m),
              ),
              Expanded(
                child: switch (state) {
                  ChangesLoading() => const Center(child: Spinner(size: 20)),
                  ChangesFailed(:final message) => _Note(message),
                  ChangesShown(files: []) => _Note(switch (state.view) {
                    PendingView() => 'Tudo commitado.',
                    TurnView() => 'Nada mudou na pasta até aqui.',
                    _ => 'Nenhum arquivo mudou.',
                  }),
                  ChangesShown(:final files) => _files(files),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// De que diff é o trecho, para o agente saber o que está lendo.
  static String _source(ChangesView view) => switch (view) {
    PendingView() => 'ainda não commitado',
    BranchView(:final branch, :final base) =>
      'branch ${branch ?? 'HEAD'} contra $base',
    CommitView(:final commit) => 'commit ${commit.sha} "${commit.subject}"',
    TurnView(:final turn, :final upTo) =>
      upTo ? 'tudo até o turno de ${turn.node}' : 'turno de ${turn.node}',
  };

  /// A revisão é do diff inteiro, como no GitHub: uma por commit, turno…
  static String _reviewKey(ChangesView view) {
    final (id, title) = switch (view) {
      PendingView() => ('pendente', 'o que não foi commitado'),
      BranchView(:final branch) => ('branch', 'branch ${branch ?? 'HEAD'}'),
      CommitView(:final commit) => (commit.sha, 'commit ${commit.sha}'),
      TurnView(:final turn, :final upTo) => (
        upTo ? 'ate-${turn.id}' : turn.id,
        'turno de ${turn.node}',
      ),
    };
    return PendingReview.diffKey(id, title);
  }

  void _jump(String path) => setState(() {
    _top = path;
    _jumps++;
  });

  Widget _files(List<ChangedPath> files) => LayoutBuilder(
    builder: (context, box) => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (box.maxWidth >= ChangesSize.withList)
          SizedBox(
            width: ChangesSize.list,
            child: ListView.builder(
              padding: const EdgeInsets.all(EgeonSpace.s2),
              itemCount: files.length,
              itemExtent: EgeonEditorSize.row,
              itemBuilder: (context, i) => _FileLine(
                file: files[i],
                seen: _seen.contains(files[i].path),
                onPressed: () => _jump(files[i].path),
              ),
            ),
          ),
        Expanded(
          child: BlocProvider(
            key: ValueKey(_reviewKey(widget.state.view)),
            create: (context) => inject<PreviewReviewCubit>((
              workbenchId: context.read<FilesCubit>().workbenchId,
              path: _reviewKey(widget.state.view),
              private: true,
            )),
            child: ChangeList(
              // A rolagem recomeça no arquivo escolhido.
              key: ValueKey('changes-list-$_jumps-${_mode.name}'),
              files: files,
              source: _source(widget.state.view),
              author: switch (widget.state.view) {
                TurnView(:final turn) => turn.node,
                _ => null,
              },
              top: _top,
              mode: _mode,
              seen: _seen,
              onSeen: _toggleSeen,
              onShow: (path) {
                _seen.remove(path);
                _jump(path);
              },
              onOpen: (path) {
                context.read<FilesCubit>().openFile(path);
                context.read<ChangesCubit>().dismiss();
              },
            ),
          ),
        ),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Text(
      text,
      style: EgeonType.body.copyWith(color: context.eg.textMuted),
    ),
  );
}

class _FileLine extends StatelessWidget {
  const _FileLine({
    required this.file,
    required this.seen,
    required this.onPressed,
  });

  final ChangedPath file;
  final bool seen;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final cut = file.path.lastIndexOf('/');
    return FilesRow(
      key: ValueKey('changed-${file.path}'),
      semanticLabel: file.path,
      onPressed: onPressed,
      children: [
        FileTypeIcon(file.path),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: file.path.substring(cut + 1)),
                if (cut > 0)
                  TextSpan(
                    text: '  ${file.path.substring(0, cut)}',
                    style: TextStyle(color: c.textMuted),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: EgeonType.small.copyWith(
              color: seen || file.mark == GitMark.deleted
                  ? c.textMuted
                  : c.textPrimary,
            ),
          ),
        ),
        if (seen)
          EgIcon(EgIcons.check, size: EgeonSize.iconSm, color: c.textMuted),
        GitLetter(file.mark),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.state,
    required this.mode,
    required this.onMode,
  });

  final ChangesOpen state;
  final DiffMode mode;
  final ValueChanged<DiffMode> onMode;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final changes = context.read<ChangesCubit>();
    final view = state.view;
    final (title, detail) = switch (view) {
      PendingView() => ('Não commitado', 'desde o último commit'),
      BranchView(:final branch, :final base) => (
        'Branch inteira',
        '${branch ?? 'HEAD'} contra $base',
      ),
      CommitView(:final commit) => (
        commit.subject,
        '${commit.sha} · ${commit.mine ? 'você' : commit.author} · '
            '${historyStamp(commit.at)}',
      ),
      TurnView(:final turn) => (
        turn.prompt?.replaceAll('\n', ' ') ?? 'Turno sem conversa',
        '${turn.node} · ${historyStamp(turn.startedAt)}',
      ),
    };
    final together = view is TurnView ? view.turn.together : const <String>[];
    final shown = state;
    final controls = Wrap(
      spacing: EgeonSpace.s2,
      runSpacing: EgeonSpace.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (view is TurnView) ...[
          SegmentedControl<bool>(
            key: const ValueKey('changes-upto'),
            label: 'O que comparar',
            options: const [
              SegmentOption(false, 'Só este turno'),
              SegmentOption(true, 'Até aqui'),
            ],
            value: view.upTo,
            onChanged: (upTo) => unawaited(
              changes.open(TurnView(view.turns, view.index, upTo: upTo)),
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                key: const ValueKey('changes-older'),
                icon: EgIcons.chevronLeft,
                tooltip: 'Turno anterior',
                compact: true,
                onPressed: switch (view.older) {
                  final to? => () => unawaited(changes.open(to)),
                  null => null,
                },
              ),
              IconButton(
                key: const ValueKey('changes-newer'),
                icon: EgIcons.chevronRight,
                tooltip: 'Turno seguinte',
                compact: true,
                onPressed: switch (view.newer) {
                  final to? => () => unawaited(changes.open(to)),
                  null => null,
                },
              ),
            ],
          ),
        ],
        SegmentedControl<DiffMode>(
          key: const ValueKey('changes-mode'),
          label: 'Como mostrar o diff',
          options: const [
            SegmentOption(DiffMode.unified, 'Unificado'),
            SegmentOption(DiffMode.sideBySide, 'Lado a lado'),
          ],
          value: mode,
          onChanged: onMode,
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s4,
        EgeonSpace.s2,
        EgeonSpace.s2,
        EgeonSpace.s2,
      ),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: EgeonSpace.s2,
        children: [
          Row(
            spacing: EgeonSpace.s3,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.label.copyWith(
                        color: c.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Row(
                      spacing: EgeonSpace.s2,
                      children: [
                        Flexible(
                          child: Text(
                            shown is ChangesShown
                                ? '$detail · ${_count(shown.files.length)}'
                                : detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EgeonType.caption.copyWith(
                              color: c.textSecondary,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ),
                        if (shown is ChangesShown)
                          AddedRemoved(
                            added: shown.added,
                            removed: shown.removed,
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const ValueKey('changes-close'),
                icon: EgIcons.x,
                tooltip: 'Voltar ao editor',
                compact: true,
                onPressed: changes.dismiss,
              ),
            ],
          ),
          controls,
          if (together.isNotEmpty)
            Text(
              '${together.join(', ')} trabalhava'
              '${together.length > 1 ? 'm' : ''} na mesma pasta: o que mudou '
              'nesse tempo aparece junto aqui.',
              key: const ValueKey('changes-together'),
              style: EgeonType.caption.copyWith(
                color: c.attention,
                fontWeight: FontWeight.w400,
              ),
            ),
        ],
      ),
    );
  }

  static String _count(int n) => n == 1 ? '1 arquivo' : '$n arquivos';
}

/// As linhas escolhidas num arquivo do diff, de [a] a [b] (em qualquer ordem),
/// pela posição nas linhas mostradas.
class PickedLines {
  const PickedLines(this.path, this.a, this.b);

  final String path;
  final int a;
  final int b;

  int get first => a < b ? a : b;
  int get last => a < b ? b : a;

  bool has(String path, int index) =>
      path == this.path && index >= first && index <= last;
}

/// Os arquivos do diff, um embaixo do outro, montados só os que estão à vista.
/// Arrastar por cima das linhas abre a caixa do pedido embaixo delas
/// (Shift-clique estende), e o que já foi pedido fica marcado (decisão 125).
class ChangeList extends StatefulWidget {
  const ChangeList({
    required this.files,
    required this.top,
    required this.mode,
    required this.seen,
    required this.onSeen,
    required this.onOpen,
    required this.onShow,
    required this.source,
    required this.author,
    super.key,
  });

  final List<ChangedPath> files;
  final String? top;
  final DiffMode mode;
  final Set<String> seen;
  final ValueChanged<String> onSeen;
  final ValueChanged<String> onOpen;

  /// Leva a lista ao arquivo.
  final ValueChanged<String> onShow;

  /// De que diff são as linhas.
  final String source;

  /// O agente do turno à vista.
  final String? author;

  @override
  State<ChangeList> createState() => _ChangeListState();
}

class _ChangeListState extends State<ChangeList> {
  static const _center = ValueKey('changes-top');

  final _rows = <String, List<DiffRow>>{};

  /// As linhas sob o arrasto; soltar as leva para a caixa.
  final _dragged = ValueNotifier<PickedLines?>(null);

  /// A última seleção que abriu a caixa: o Shift-clique estende dela.
  PickedLines? _last;
  StreamSubscription<PreviewError>? _failures;
  StreamSubscription<PreviewReviewState>? _states;
  var _writing = false;

  /// Onde o botão desceu, antes de virar seleção.
  ({_Line line, Offset at})? _down;

  @override
  void initState() {
    super.initState();
    _build();
    final review = context.read<PreviewReviewCubit>();
    _writing = review.state.writing != null;
    _failures = review.failures.listen((error) {
      if (mounted) showReviewFailure(context, error);
    });
    // Fechada a caixa, o Esc volta a ser o da tela.
    _states = review.stream.listen((state) {
      final writing = state.writing != null;
      if (_writing && !writing && mounted) Focus.of(context).requestFocus();
      _writing = writing;
    });
  }

  @override
  void dispose() {
    unawaited(_failures?.cancel());
    unawaited(_states?.cancel());
    _dragged.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(ChangeList old) {
    super.didUpdateWidget(old);
    if (!identical(old.files, widget.files)) _build();
  }

  void _build() {
    _rows.clear();
    for (final f in widget.files) {
      _rows[f.path] = changeRows(f.hunks, mode: widget.mode);
    }
  }

  void _start(PickedLines picked) {
    final rows = _rows[picked.path];
    if (rows == null || picked.last >= rows.length) return;
    final chosen = rows.sublist(picked.first, picked.last + 1);
    final (:text, :from, :to) = diffText(chosen);
    final name = picked.path.split('/').last;
    final lines = from == to ? '$from' : '$from–$to';
    final review = context.read<PreviewReviewCubit>();
    final open = review.state.writing;
    _last = picked;
    if (widget.author case final author?) review.author(author);
    review.start(
      ReviewDraft(
        // Estender a seleção não apaga o que já se digitou.
        id: open?.editing == null ? open?.id : null,
        section: '$name:$lines',
        from: from,
        to: to,
        excerpt: text,
        lastBlock: 0,
        diff: spanOf(picked.path, chosen),
        // O texto vai junto: a linha removida, ou a de um commit antigo, não
        // está no arquivo de agora.
        quote: MessageQuote(
          label: '$name:$lines · diff',
          language: 'diff',
          snippet:
              '# ${picked.path} (${ReviewComment.linesLabel(from, to)}), '
              '${widget.source}\n$text',
        ),
      ),
    );
  }

  _Line? _lineAt(Offset position) {
    final result = HitTestResult();
    WidgetsBinding.instance.hitTestInView(
      result,
      position,
      View.of(context).viewId,
    );
    for (final entry in result.path) {
      if (entry.target case RenderMetaData(:final _Line metaData)) {
        return metaData;
      }
    }
    return null;
  }

  void _press(PointerDownEvent event) {
    if (event.buttons != kPrimaryButton) return;
    final line = _lineAt(event.position);
    final last = _last;
    if (line != null &&
        last != null &&
        last.path == line.path &&
        context.read<PreviewReviewCubit>().state.writing != null &&
        HardwareKeyboard.instance.isShiftPressed) {
      _start(PickedLines(line.path, last.a, line.index));
      return;
    }
    _down = line == null ? null : (line: line, at: event.position);
  }

  void _drag(PointerMoveEvent event) {
    final down = _down;
    if (down == null) return;
    final current = _dragged.value;
    if (current == null &&
        (event.position - down.at).distance < kPrecisePointerPanSlop) {
      return;
    }
    final line = _lineAt(event.position);
    final path = down.line.path;
    _dragged.value = PickedLines(
      path,
      down.line.index,
      line != null && line.path == path
          ? line.index
          : current?.b ?? down.line.index,
    );
  }

  void _release(PointerEvent event) {
    final dragged = _dragged.value;
    _down = null;
    _dragged.value = null;
    if (dragged != null && event is PointerUpEvent) _start(dragged);
  }

  /// Onde cada pedido está nas linhas de [path].
  List<_Mark> _marksOf(String path, PreviewReviewState review) {
    final c = context.eg;
    final rows = _rows[path]!;
    _Mark? mark(
      DiffSpan? span,
      Color? color, {
      (int, ReviewComment)? pending,
      SentReview? sent,
    }) {
      if (span == null || span.path != path) return null;
      final at = rowsOf(rows, span);
      return at == null
          ? null
          : _Mark(at.first, at.last, color, pending: pending, sent: sent);
    }

    return [
      ?mark(review.writing?.diff, c.editorSelection),
      for (final (i, p) in review.pending.indexed)
        ?mark(p.diff, c.previewMark, pending: (i + 1, p)),
      for (final s in review.sent)
        ?mark(s.comment.diff, reviewTint(c, s), sent: s),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final files = widget.files;
    final found = files.indexWhere((f) => f.path == widget.top);
    final at = found < 0 ? 0 : found;
    final review = context.watch<PreviewReviewCubit>().state;
    final before = [for (final f in files.take(at)) ..._items(f, review)];
    final after = [for (final f in files.skip(at)) ..._items(f, review)];
    final bar = review.pending.isNotEmpty && review.agent != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        Listener(
          onPointerDown: _press,
          onPointerMove: _drag,
          onPointerUp: _release,
          onPointerCancel: _release,
          // Linha longa quebra e a altura varia: em vez de somar alturas para
          // saltar a um arquivo, a rolagem nasce nele e cresce para os dois
          // lados.
          child: CustomScrollView(
            center: _center,
            slivers: [
              SliverList.builder(
                itemCount: before.length,
                itemBuilder: (context, i) =>
                    _item(context, before[before.length - 1 - i]),
              ),
              SliverList.builder(
                key: _center,
                itemCount: after.length,
                itemBuilder: (context, i) => _item(context, after[i]),
              ),
              // A barra da revisão não tapa as últimas linhas.
              if (bar)
                const SliverToBoxAdapter(
                  child: SizedBox(height: EgeonSpace.s8 * 2),
                ),
            ],
          ),
        ),
        if (bar)
          Positioned(
            left: 0,
            right: 0,
            bottom: EgeonSpace.s3,
            child: Center(
              child: PreviewReviewBar(
                state: review,
                onShow: (comment) {
                  context.read<PreviewReviewCubit>().reopen(comment);
                  if (comment.diff case final diff?) widget.onShow(diff.path);
                },
              ),
            ),
          ),
      ],
    );
  }

  Iterable<_Item> _items(ChangedPath file, PreviewReviewState review) sync* {
    yield _FileHead(file);
    if (widget.seen.contains(file.path)) return;
    if (file.binary) {
      yield const _Remark('Arquivo binário.');
    } else if (file.hunks.isEmpty && !file.truncated) {
      yield _Remark(
        file.from == null ? 'Sem linhas para mostrar.' : 'Só mudou de nome.',
      );
    }
    final marks = _marksOf(file.path, review);
    for (final (i, row) in _rows[file.path]!.indexed) {
      yield _Line(file.path, i, row, [
        for (final m in marks)
          if (i >= m.first && i <= m.last) m,
      ]);
    }
    if (file.truncated) {
      yield const _Remark(
        'Diff grande demais para mostrar inteiro: abra o arquivo.',
      );
    }
  }

  Widget _item(BuildContext context, _Item item) => switch (item) {
    _FileHead(:final file) => _Head(
      file: file,
      seen: widget.seen.contains(file.path),
      onSeen: () => widget.onSeen(file.path),
      onOpen: file.mark == GitMark.deleted
          ? null
          : () => widget.onOpen(file.path),
    ),
    _Remark(:final text) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s4,
        vertical: EgeonSpace.s2,
      ),
      child: Text(
        text,
        style: EgeonType.small.copyWith(color: context.eg.textMuted),
      ),
    ),
    final _Line line => _line(line),
  };

  Widget _line(_Line line) {
    final c = context.eg;
    final review = context.read<PreviewReviewCubit>();
    final color = line.marks.map((m) => m.color).nonNulls.firstOrNull;
    final starting = [
      for (final m in line.marks)
        if (m.first == line.index) m,
    ];
    final pending = [for (final m in starting) ?m.pending];
    final sent = [for (final m in starting) ?m.sent];
    final row = MetaData(
      metaData: line,
      behavior: HitTestBehavior.opaque,
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        child: ValueListenableBuilder(
          valueListenable: _dragged,
          child: DiffRowView(row: line.row, mode: widget.mode),
          builder: (context, dragged, child) => DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              color: dragged != null && dragged.has(line.path, line.index)
                  ? c.editorSelection
                  : color,
            ),
            child: child,
          ),
        ),
      ),
    );
    final noted = pending.isEmpty && sent.isEmpty
        ? row
        : Stack(
            clipBehavior: Clip.none,
            children: [
              row,
              Positioned(
                right: EgeonSpace.s3,
                top: 0,
                bottom: 0,
                child: OverflowBox(
                  fit: OverflowBoxFit.deferToChild,
                  maxHeight: double.infinity,
                  child: ReviewNotes(
                    pending: pending,
                    sent: sent,
                    onReopen: review.reopen,
                    onDismiss: review.dismiss,
                    onTalkTo: FilesActions.maybeOf(context)?.onTalkTo,
                  ),
                ),
              ),
            ],
          );
    final draft = review.state.writing;
    final writing = line.marks.any(
      (m) => m.pending == null && m.sent == null && m.last == line.index,
    );
    if (draft == null || !writing) return noted;
    return _KeptAlive(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          noted,
          Padding(
            padding: const EdgeInsets.all(EgeonSpace.s3),
            child: SizedBox(
              width: EgeonPreviewSize.commentWidth,
              child: PreviewCommentBox(
                // Global: trocar de modo, ou o diff andar, remonta a linha, e o
                // que se digitou vai junto.
                key: GlobalObjectKey(draft.id),
                draft: draft,
                state: review.state,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Um pedido nas linhas [first]..[last] mostradas; sem [pending] nem [sent], é
/// o que está sendo escrito.
class _Mark {
  const _Mark(this.first, this.last, this.color, {this.pending, this.sent});

  final int first;
  final int last;
  final Color? color;
  final (int, ReviewComment)? pending;
  final SentReview? sent;
}

/// A caixa aberta não se desmonta ao rolar para longe.
class _KeptAlive extends StatefulWidget {
  const _KeptAlive({required this.child});

  final Widget child;

  @override
  State<_KeptAlive> createState() => _KeptAliveState();
}

class _KeptAliveState extends State<_KeptAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

sealed class _Item {
  const _Item();
}

final class _FileHead extends _Item {
  const _FileHead(this.file);

  final ChangedPath file;
}

final class _Remark extends _Item {
  const _Remark(this.text);

  final String text;
}

final class _Line extends _Item {
  const _Line(this.path, this.index, this.row, this.marks);

  final String path;
  final int index;
  final DiffRow row;

  /// Os pedidos que passam por ela.
  final List<_Mark> marks;
}

class _Head extends StatelessWidget {
  const _Head({
    required this.file,
    required this.seen,
    required this.onSeen,
    required this.onOpen,
  });

  final ChangedPath file;
  final bool seen;
  final VoidCallback onSeen;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final from = file.from;
    final cut = file.path.lastIndexOf('/');
    return Container(
      height: EgeonEditorSize.crumb,
      padding: const EdgeInsets.only(left: EgeonSpace.s3, right: EgeonSpace.s2),
      decoration: BoxDecoration(
        color: c.carbon,
        border: Border.symmetric(horizontal: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s2,
        children: [
          Expanded(
            child: Pressable(
              key: ValueKey('change-head-${file.path}'),
              onPressed: onSeen,
              semanticLabel: seen
                  ? 'Mostrar ${file.path}'
                  : 'Recolher ${file.path}',
              builder: (context, s) => Row(
                spacing: EgeonSpace.s2,
                children: [
                  EgIcon(
                    seen ? EgIcons.chevronRight : EgIcons.chevronDown,
                    size: EgeonSize.iconSm,
                    color: s.hovered ? c.textPrimary : c.textSecondary,
                  ),
                  FileTypeIcon(file.path),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        text: file.path.substring(cut + 1),
                        children: [
                          TextSpan(
                            text: [
                              if (cut > 0) '  ${file.path.substring(0, cut)}',
                              if (from != null) '  antes $from',
                            ].join(),
                            style: TextStyle(color: c.textMuted),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.monoMeta.copyWith(
                        color: seen ? c.textMuted : c.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AddedRemoved(added: file.added, removed: file.removed),
          GitLetter(file.mark),
          Button(
            key: ValueKey('change-seen-${file.path}'),
            label: 'Visto',
            icon: seen ? EgIcons.check : null,
            size: ButtonSize.sm,
            kind: ButtonKind.ghost,
            onPressed: onSeen,
          ),
          IconButton(
            key: ValueKey('change-open-${file.path}'),
            icon: EgIcons.edit,
            tooltip: 'Abrir o arquivo',
            compact: true,
            onPressed: onOpen,
          ),
        ],
      ),
    );
  }
}
