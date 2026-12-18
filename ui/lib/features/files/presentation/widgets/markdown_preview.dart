import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/utils/markdown.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../commons/widgets/eg/text_area.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../commons/widgets/md_text.dart';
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

class _PreviewBody extends StatefulWidget {
  const _PreviewBody({required this.path, required this.shown});

  final String path;
  final PreviewShown shown;

  @override
  State<_PreviewBody> createState() => _PreviewBodyState();
}

class _PreviewBodyState extends State<_PreviewBody> {
  final _scroll = ScrollController();
  final _selection = FocusNode(skipTraversal: true, debugLabel: 'preview');
  final _region = GlobalKey<SelectableRegionState>();
  final _headings = <int, GlobalKey>{};
  final _list = GlobalKey();

  /// A altura de cada bloco já medido (com a caixa de comentário, se houver):
  /// a lista é preguiçosa, e o índice salta para blocos que nunca montaram.
  final _heights = <int, double>{};
  var _tracking = false;

  /// O índice levou a leitura a um título: a seção é a do clique, não a
  /// das que passam no caminho.
  var _settling = false;
  final _current = ValueNotifier<int>(0);
  String _selected = '';

  /// Um botão desceu na leitura (fora da caixa): a soltura dele fecha a
  /// seleção. O Flutter entrega a soltura a quem recebeu a descida, mesmo
  /// com o mouse sobre o índice ou fora da janela.
  var _armed = false;

  /// O botão desceu na caixa de comentário: não é seleção nova.
  var _inBox = false;

  /// O que cada bloco tem selecionado, do próprio `SelectableRegion` (sem
  /// comparar texto: lista, tabela, código e alerta desenham mais que o
  /// `plain`).
  final _blockSelections = <int, SelectionListenerNotifier>{};

  SelectionListenerNotifier _selectionOf(int block) =>
      _blockSelections.putIfAbsent(block, SelectionListenerNotifier.new);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_track);
  }

  @override
  void didUpdateWidget(_PreviewBody old) {
    super.didUpdateWidget(old);
    final count = widget.shown.blocks.length;
    for (final block in [..._blockSelections.keys]) {
      if (block >= count) {
        // A vista desmonta o listener deste bloco neste mesmo quadro.
        final gone = _blockSelections.remove(block)!;
        WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
      }
    }
  }

  @override
  void dispose() {
    for (final n in _blockSelections.values) {
      n.dispose();
    }
    _scroll.dispose();
    _selection.dispose();
    _current.dispose();
    super.dispose();
  }

  PreviewReviewCubit get _review => context.read<PreviewReviewCubit>();

  GlobalKey _keyOf(int block) => _headings.putIfAbsent(block, GlobalKey.new);

  /// A rolagem pede a seção do topo uma vez por quadro, depois do layout.
  void _track() {
    if (_tracking || _settling) return;
    _tracking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tracking = false;
      if (mounted) _current.value = _sectionAtTop();
    });
  }

  /// O bloco no topo da leitura, pelos filhos montados da lista (só os da
  /// tela), e a seção dele por busca binária nos títulos.
  int _sectionAtTop() {
    final sliver = _list.currentContext?.findRenderObject();
    if (sliver is! RenderSliverMultiBoxAdaptor || !sliver.attached) {
      return _current.value;
    }
    final top = sliver.constraints.scrollOffset + 48;
    var block = 0;
    for (var child = sliver.firstChild; child != null;) {
      final data = child.parentData! as SliverMultiBoxAdaptorParentData;
      if (child.hasSize) _heights[data.index!] = child.size.height;
      if ((data.layoutOffset ?? 0) <= top) block = data.index!;
      child = sliver.childAfter(child);
    }
    final sections = widget.shown.sections;
    var low = 0;
    var high = sections.length - 1;
    var found = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (sections[mid].block <= block) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found;
  }

  /// O índice leva ao título: pela altura medida (a média para os blocos
  /// que nunca montaram) e, montado o título, acerta nele.
  void _jump(int section) {
    final block = widget.shown.sections[section].block;
    _settling = true;
    _current.value = section;
    void settled() => _settling = false;
    if (_headings[block]?.currentContext case final built?) {
      unawaited(
        Scrollable.ensureVisible(
          built,
          duration: EgeonMotion.base,
          curve: Curves.easeOut,
        ).whenComplete(settled),
      );
      return;
    }
    var tries = 5;
    void approach() {
      if (!mounted || !_scroll.hasClients) return settled();
      if (_headings[block]?.currentContext case final built?) {
        Scrollable.ensureVisible(built);
        return settled();
      }
      _measureMounted();
      final position = _scroll.position;
      _scroll.jumpTo(_offsetOf(block).clamp(0, position.maxScrollExtent));
      if (--tries > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => approach());
        WidgetsBinding.instance.ensureVisualUpdate();
      } else {
        settled();
      }
    }

    approach();
  }

  /// Guarda a altura dos blocos montados agora.
  void _measureMounted() {
    final sliver = _list.currentContext?.findRenderObject();
    if (sliver is! RenderSliverMultiBoxAdaptor || !sliver.attached) return;
    for (var child = sliver.firstChild; child != null;) {
      final data = child.parentData! as SliverMultiBoxAdaptorParentData;
      if (child.hasSize) _heights[data.index!] = child.size.height;
      child = sliver.childAfter(child);
    }
  }

  /// Onde começa o bloco [block]: as alturas medidas e, para as que nunca
  /// se mediram, a média.
  double _offsetOf(int block) {
    final known = _heights.values;
    final average = known.isEmpty
        ? EgeonPreviewSize.blockGap * 4
        : known.fold<double>(0, (a, b) => a + b) / known.length;
    var offset = EgeonPreviewSize.readPadding.top;
    for (var i = 0; i < block; i++) {
      offset += _heights[i] ?? average;
    }
    return offset;
  }

  String _sectionOf(int block) =>
      widget.shown.sectionOf(block)?.title ?? widget.path.split('/').last;

  /// O comentário sobre o bloco [index] inteiro: o marcador e o "Responder".
  void _commentBlock(int index) {
    final b = widget.shown.blocks[index];
    final plain = b.block.plain;
    _review.start(
      ReviewDraft(
        section: _sectionOf(index),
        from: b.from,
        to: b.to,
        // O bloco inteiro: as linhas bastam, sem trecho à parte.
        excerpt: '',
        lastBlock: index,
        marks: {index: (start: 0, end: plain.length)},
      ),
    );
  }

  /// Um botão desceu na leitura. A caixa de comentário fica dentro dela e
  /// avisa antes (o `Listener` mais fundo recebe primeiro), no mesmo evento.
  void _pressed() {
    if (_inBox) {
      _inBox = false;
      return;
    }
    _armed = true;
    // A seleção anterior não vale para este gesto, nem se a região só a
    // limpar depois.
    _selected = '';
  }

  void _lifted({required bool released}) {
    if (!_armed) return;
    _armed = false;
    if (released) _released();
  }

  /// Soltou o mouse com texto selecionado: abre o comentário sobre ele.
  void _released() {
    // A seleção fecha depois deste evento; o quadro seguinte a lê. Sem
    // pedir o quadro, ninguém o pede: a caixa só abria no próximo hover.
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selected = _selected.trim();
      if (selected.isEmpty) return;
      final blocks = widget.shown.blocks;
      final ranges = <int, SelectedContentRange>{
        for (final (i, _) in blocks.indexed)
          if (_blockSelections[i] case final n?
              when n.registered &&
                  n.selection.status == SelectionStatus.uncollapsed)
            i: ?n.selection.range,
      };
      if (ranges.isEmpty) return;
      final keys = ranges.keys.toList()..sort();
      // O trecho marcado no bloco vem do texto quando ele bate com o
      // `plain`; senão, o pedaço que a seleção cobre do bloco.
      final found = locateSelection([
        for (final b in blocks) b.block,
      ], selected);
      final marks = <int, MdMark>{
        for (final i in keys)
          i:
              found?.marks[i] ??
              _clamp(ranges[i]!, blocks[i].block.plain.length),
      };
      _review.start(
        ReviewDraft(
          section: _sectionOf(keys.first),
          from: blocks[keys.first].from,
          to: blocks[keys.last].to,
          excerpt: selected,
          lastBlock: keys.last,
          marks: marks,
        ),
      );
      _region.currentState?.clearSelection();
    });
  }

  static MdMark _clamp(SelectedContentRange range, int length) {
    final a = range.startOffset < range.endOffset
        ? range.startOffset
        : range.endOffset;
    final b = range.startOffset < range.endOffset
        ? range.endOffset
        : range.startOffset;
    return (start: a.clamp(0, length), end: b.clamp(0, length));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final review = context.watch<PreviewReviewCubit>().state;
    final draft = switch (review) {
      ReviewWriting(:final draft) => draft,
      ReviewSending(:final draft) => draft,
      ReviewIdle() => null,
    };
    final shown = widget.shown;
    final style = MdStyle.document(c);
    Widget item(int i) {
      final b = shown.blocks[i];
      final row = SelectionListener(
        selectionNotifier: _selectionOf(i),
        child: _BlockRow(
          key: b.block is MdHeading ? _keyOf(i) : null,
          block: b.block,
          style: style,
          top: _topGap(b.block, i),
          bottom: _bottomGap(b.block),
          pending: review.pendingIn(b.from, b.to),
          sent: review.sentIn(b.from, b.to),
          canComment: review.agent != null,
          index: i,
          // O trecho é do bloco onde foi feito: se o arquivo mudou e o bloco
          // já não cobre as linhas do comentário, ele não pinta texto alheio.
          comments: [
            for (final comment in review.pending)
              if (comment.marks.containsKey(i) &&
                  comment.from <= b.to &&
                  comment.to >= b.from)
                comment,
          ],
          agent: review.agent,
          draftMark: draft?.marks[i],
          onReopen: _review.reopen,
          onComment: () => _commentBlock(i),
        ),
      );
      // A linha fica sempre no mesmo lugar da Column: trocar a forma do item
      // ao abrir a caixa recriaria o SelectionListener com o mesmo notifier.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          if (draft != null && draft.lastBlock == i)
            Listener(
              onPointerDown: (_) => _inBox = true,
              child: SelectionContainer.disabled(
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: EgeonPreviewSize.markerOffset,
                    top: EgeonSpace.s1,
                    bottom: EgeonPreviewSize.blockGap,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: EgeonPreviewSize.commentWidth,
                      ),
                      child: _CommentBox(
                        key: ValueKey('comment-${draft.from}-${draft.to}'),
                        draft: draft,
                        state: review,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }

    // Uma lista preguiçosa: só os blocos da tela se montam, medem e pintam
    // (cada um atrás do próprio RepaintBoundary). A seleção vale entre os
    // blocos montados, como numa lista de chat.
    final reading = Listener(
      onPointerDown: (_) => _pressed(),
      onPointerUp: (_) => _lifted(released: true),
      onPointerCancel: (_) => _lifted(released: false),
      child: SelectableRegion(
        key: _region,
        focusNode: _selection,
        selectionControls: emptyTextSelectionControls,
        onSelectionChanged: (content) => _selected = content?.plainText ?? '',
        child: CustomScrollView(
          key: const ValueKey('preview-scroll'),
          controller: _scroll,
          slivers: [
            SliverPadding(
              key: const ValueKey('preview-reading'),
              // O marcador ocupa os 30 da esquerda de cada bloco.
              padding: EgeonPreviewSize.readPadding.copyWith(
                left:
                    EgeonPreviewSize.readPadding.left -
                    EgeonPreviewSize.markerOffset,
              ),
              sliver: SliverList(
                key: _list,
                delegate: SliverChildBuilderDelegate(
                  (context, i) => item(i),
                  childCount: shown.blocks.length,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final toc =
            shown.sections.isNotEmpty &&
            constraints.maxWidth >=
                EgeonPreviewSize.readMin + EgeonPreviewSize.toc;
        return Stack(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: reading),
                if (toc)
                  _Toc(
                    sections: shown.sections,
                    current: _current,
                    onJump: _jump,
                  ),
              ],
            ),
            if (review.pending.isNotEmpty && review.agent != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: EgeonSpace.s5,
                child: Center(child: _ReviewBar(state: review)),
              ),
          ],
        );
      },
    );
  }

  double _topGap(MdBlock block, int index) => switch (block) {
    MdHeading(:final level) when level > 1 && index > 0 =>
      EgeonPreviewSize.sectionGap - EgeonPreviewSize.blockGap,
    _ => 0,
  };

  double _bottomGap(MdBlock block) => switch (block) {
    MdHeading(level: 1) => EgeonPreviewSize.blockGap,
    MdHeading() => EgeonPreviewSize.headingGap,
    MdBullet() || MdNumbered() => EgeonSpace.s1,
    _ => EgeonPreviewSize.blockGap,
  };
}

/// Um bloco com o marcador de 20 à esquerda: o número de comentários
/// juntados, ✓ quando já foi comentado, e no hover o balão que comenta o
/// bloco inteiro.
class _BlockRow extends StatefulWidget {
  const _BlockRow({
    required this.block,
    required this.style,
    required this.top,
    required this.bottom,
    required this.pending,
    required this.sent,
    required this.canComment,
    required this.index,
    required this.comments,
    required this.agent,
    required this.draftMark,
    required this.onReopen,
    required this.onComment,
    super.key,
  });

  final MdBlock block;
  final MdStyle style;
  final double top;
  final double bottom;
  final int pending;
  final bool sent;
  final bool canComment;
  final int index;

  /// Os comentários juntados com trecho neste bloco.
  final List<ReviewComment> comments;

  /// Quem recebe a revisão: a cor do destaque.
  final String? agent;

  /// O trecho selecionado, enquanto a caixa está aberta.
  final MdMark? draftMark;
  final ValueChanged<ReviewComment> onReopen;
  final VoidCallback onComment;

  @override
  State<_BlockRow> createState() => _BlockRowState();
}

class _BlockRowState extends State<_BlockRow> {
  var _hover = false;

  /// O mouse no selo: todos os trechos do bloco ficam mais fortes.
  var _badgeHover = false;

  /// O trecho com o mouse em cima.
  ReviewComment? _hot;

  @override
  void didUpdateWidget(_BlockRow old) {
    super.didUpdateWidget(old);
    // Selo e trecho que saem da tela não avisam a saída do mouse.
    if (widget.comments.isEmpty) _badgeHover = false;
    if (!widget.comments.any((c) => identical(c, _hot))) _hot = null;
  }

  void _hotChanged(ReviewComment comment, bool on) {
    // O trecho que some da tela (enviado, ou o bloco que saiu da lista)
    // avisa a saída do mouse depois do fim.
    if (!mounted) return;
    final next = on ? comment : (identical(_hot, comment) ? null : _hot);
    if (!identical(next, _hot)) setState(() => _hot = next);
  }

  List<MdHighlight> _highlights(EgeonColors c) {
    final agent = widget.agent;
    final tint = agent == null ? c.accent : agentColor(c, agent);
    return [
      for (final comment in widget.comments)
        MdHighlight(
          comment.marks[widget.index]!,
          style: c.previewPending(
            tint,
            hot: _badgeHover || identical(_hot, comment),
          ),
          onTap: () => widget.onReopen(comment),
          onHover: (on) => _hotChanged(comment, on),
        ),
      if (widget.draftMark case final mark?)
        MdHighlight(mark, style: c.previewDraft),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final block = widget.block;
    final commentable = widget.canComment && block is! MdRule;
    final Widget? marker = switch ((widget.pending, widget.sent, _hover)) {
      (final n, _, _) when n > 0 => MouseRegion(
        onEnter: (_) => setState(() => _badgeHover = true),
        onExit: (_) {
          if (mounted) setState(() => _badgeHover = false);
        },
        child: _Marker(
          key: const ValueKey('marker-count'),
          background: c.accentSoft,
          child: Text(
            '$n',
            style: EgeonEditorType.tag.copyWith(color: c.accent),
          ),
        ),
      ),
      (_, true, _) => _Marker(
        key: const ValueKey('marker-sent'),
        background: c.steelActive,
        child: EgIcon(EgIcons.check, size: 10, color: c.textSecondary),
      ),
      (_, _, true) when commentable => _Marker(
        key: const ValueKey('marker-comment'),
        background: c.steel,
        child: EgIcon(EgIcons.message, size: 12, color: c.textSecondary),
      ),
      _ => null,
    };
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Padding(
        padding: EdgeInsets.only(top: widget.top, bottom: widget.bottom),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: EgeonPreviewSize.markerOffset,
              child: marker == null
                  ? null
                  : Align(
                      alignment: Alignment.topLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: commentable
                            ? Pressable(
                                onPressed: widget.onComment,
                                semanticLabel: 'Comentar',
                                builder: (context, _) => marker,
                              )
                            : marker,
                      ),
                    ),
            ),
            Expanded(
              child: MdBlockView(
                block: block,
                style: widget.style,
                highlights: _highlights(c),
                alertAction: (alert) =>
                    alert.kind == MdAlertKind.question && commentable
                    ? Pressable(
                        key: const ValueKey('preview-answer'),
                        onPressed: widget.onComment,
                        builder: (context, s) => Text(
                          'Responder',
                          style: widget.style.base.copyWith(
                            color: s.hovered ? c.accentHover : c.accent,
                          ),
                        ),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Marker extends StatelessWidget {
  const _Marker({required this.background, required this.child, super.key});

  final Color background;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: EgeonPreviewSize.marker,
    height: EgeonPreviewSize.marker,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(EgeonRadius.sm),
    ),
    child: child,
  );
}

/// "Comentário em `seção` · para `agente`", o campo e Cancelar / Enviar
/// agora (⌘↵) / Adicionar à revisão (↵), em vidro.
class _CommentBox extends StatefulWidget {
  const _CommentBox({required this.draft, required this.state, super.key});

  final ReviewDraft draft;
  final PreviewReviewState state;

  @override
  State<_CommentBox> createState() => _CommentBoxState();
}

class _CommentBoxState extends State<_CommentBox> {
  late final _text = TextEditingController(text: widget.draft.text);
  late final _focus = FocusNode(
    debugLabel: 'comment',
    onKeyEvent: (node, event) => _key(event),
  );

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  PreviewReviewCubit get _review => context.read<PreviewReviewCubit>();

  KeyEventResult _key(KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _review.cancel();
      return KeyEventResult.handled;
    }
    final enter =
        event.logicalKey == LogicalKeyboardKey.enter ||
        event.logicalKey == LogicalKeyboardKey.numpadEnter;
    final keyboard = HardwareKeyboard.instance;
    if (!enter || keyboard.isShiftPressed) return KeyEventResult.ignored;
    if (keyboard.isMetaPressed || keyboard.isControlPressed) {
      unawaited(_review.sendNow(_text.text));
    } else {
      _review.add(_text.text);
    }
    return KeyEventResult.handled;
  }

  void _pickAgent(BuildContext anchorContext) {
    final box = anchorContext.findRenderObject()! as RenderBox;
    final c = context.eg;
    showMenu(
      context,
      anchor: box.localToGlobal(Offset.zero) & box.size,
      width: 200,
      items: [
        for (final agent in widget.state.agents)
          MenuItem(
            agent,
            checked: agent == widget.state.agent,
            leading: Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: agentColor(c, agent),
                shape: BoxShape.circle,
              ),
            ),
            onSelected: () => _review.retarget(agent),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = widget.state.agent;
    final sending = widget.state is ReviewSending;
    final empty = _text.text.trim().isEmpty;
    final meta = EgeonType.caption.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w400,
    );
    return GlassSurface(
      radius: EgeonRadius.lg,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            spacing: EgeonSpace.s2,
            children: [
              EgIcon(EgIcons.message, size: 14, color: c.textSecondary),
              Flexible(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Comentário em '),
                      TextSpan(
                        text: widget.draft.section,
                        style: TextStyle(color: c.textPrimary),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: meta,
                ),
              ),
              const Spacer(),
              // Sem ninguém para receber, a caixa diz, e os botões ficam
              // desabilitados à vista (nunca um clique que não faz nada).
              if (agent == null)
                Text(
                  'nenhum agente na bancada',
                  key: const ValueKey('comment-no-agent'),
                  style: meta.copyWith(color: c.textMuted),
                ),
              if (agent != null)
                Builder(
                  builder: (anchor) => Pressable(
                    key: const ValueKey('comment-agent'),
                    onPressed: widget.state.agents.length > 1
                        ? () => _pickAgent(anchor)
                        : null,
                    builder: (context, s) => Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'para '),
                          TextSpan(
                            text: agent,
                            style: TextStyle(
                              color: agentColor(c, agent),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      style: meta,
                    ),
                  ),
                ),
            ],
          ),
          TextArea(
            key: const ValueKey('comment-field'),
            controller: _text,
            focusNode: _focus,
            autofocus: true,
            rows: EgeonPreviewSize.commentRows,
            maxRows: EgeonPreviewSize.commentMaxRows,
            placeholder: 'O que mudar aqui…',
          ),
          Row(
            spacing: EgeonSpace.s2,
            children: [
              Button(
                key: const ValueKey('comment-cancel'),
                label: 'Cancelar',
                kind: ButtonKind.ghost,
                size: ButtonSize.sm,
                onPressed: _review.cancel,
              ),
              const Spacer(),
              Button(
                key: const ValueKey('comment-send-now'),
                label: 'Enviar agora',
                size: ButtonSize.sm,
                kbd: usesCommandKey ? '⌘↵' : 'Ctrl+↵',
                loading: sending,
                onPressed: empty || agent == null
                    ? null
                    : () => unawaited(_review.sendNow(_text.text)),
              ),
              Button(
                key: const ValueKey('comment-add'),
                label: 'Adicionar à revisão',
                kind: ButtonKind.primary,
                size: ButtonSize.sm,
                kbd: '↵',
                onPressed: empty || agent == null || sending
                    ? null
                    : () => _review.add(_text.text),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A barra de vidro no pé: "2 comentários na revisão para claude",
/// Descartar e Enviar revisão.
class _ReviewBar extends StatelessWidget {
  const _ReviewBar({required this.state});

  final PreviewReviewState state;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final review = context.read<PreviewReviewCubit>();
    final count = state.pending.length;
    final agent = state.agent!;
    return GlassSurface(
      key: const ValueKey('review-bar'),
      radius: 14,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s3,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 20),
            height: 20,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.accent,
              borderRadius: BorderRadius.circular(EgeonRadius.full),
            ),
            child: Text(
              '$count',
              style: EgeonEditorType.tag.copyWith(
                color: c.obsidian,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: count == 1
                      ? 'comentário na revisão para '
                      : 'comentários na revisão para ',
                ),
                TextSpan(
                  text: agent,
                  style: TextStyle(color: agentColor(c, agent)),
                ),
              ],
            ),
            style: EgeonType.small.copyWith(color: c.textPrimary),
          ),
          Button(
            key: const ValueKey('review-discard'),
            label: 'Descartar',
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: review.discard,
          ),
          Button(
            key: const ValueKey('review-send'),
            label: 'Enviar revisão',
            kind: ButtonKind.primary,
            size: ButtonSize.sm,
            loading: state is ReviewSending,
            onPressed: () => unawaited(review.sendAll()),
          ),
        ],
      ),
    );
  }
}

/// "Neste documento": os títulos, o da leitura em destaque e o ponto laranja
/// na seção com pergunta aberta. Clicar leva até ela.
class _Toc extends StatefulWidget {
  const _Toc({
    required this.sections,
    required this.current,
    required this.onJump,
  });

  final List<PreviewSection> sections;
  final ValueNotifier<int> current;
  final ValueChanged<int> onJump;

  @override
  State<_Toc> createState() => _TocState();
}

class _TocState extends State<_Toc> {
  final _scroll = ScrollController();

  /// As entradas do índice (títulos até `###`) e a posição de cada seção
  /// nele.
  late List<(int, PreviewSection)> _shown;
  late Map<int, int> _rowOf;
  late int _top;

  /// Uma linha mais o vão até a próxima: a lista tem altura fixa por item.
  static const _extent = EgeonEditorSize.row + EgeonSpace.s1;

  @override
  void initState() {
    super.initState();
    _index();
    widget.current.addListener(_follow);
  }

  @override
  void didUpdateWidget(_Toc old) {
    super.didUpdateWidget(old);
    if (old.sections != widget.sections) _index();
    if (old.current != widget.current) {
      old.current.removeListener(_follow);
      widget.current.addListener(_follow);
    }
  }

  void _index() {
    _shown = [
      for (final (i, s) in widget.sections.indexed)
        if (s.level <= 3) (i, s),
    ];
    _rowOf = {for (final (row, e) in _shown.indexed) e.$1: row};
    // O nível mais alto do documento é a margem; cada nível abaixo recua.
    _top = _shown.fold<int>(6, (low, e) => e.$2.level < low ? e.$2.level : low);
  }

  @override
  void dispose() {
    widget.current.removeListener(_follow);
    _scroll.dispose();
    super.dispose();
  }

  /// Onde a animação em curso vai parar: a folga se mede contra ela, e um
  /// alvo novo no meio do caminho não faz o índice ir e voltar.
  double? _aim;

  /// O clique já mostra a seção: a troca que ele causa não rola o índice.
  var _clicked = false;

  void _press(int index) {
    if (widget.current.value != index) _clicked = true;
    widget.onJump(index);
  }

  /// Índice maior que a tela: a seção da leitura fica no terço de cima. Entre
  /// 15% e 45% da altura ela anda sem o índice rolar; saindo dessa faixa, ele
  /// desliza até ela ficar a 1/3 do topo, dentro dos limites da lista.
  void _follow() {
    if (_clicked) {
      _clicked = false;
      return;
    }
    final row = _rowOf[widget.current.value];
    if (row == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    final view = position.viewportDimension;
    if (view <= 0) return;
    final at = _aim ?? position.pixels;
    final middle = row * _extent + _extent / 2;
    final share = (middle - at) / view;
    if (share >= EgeonPreviewSize.tocFollowTop &&
        share <= EgeonPreviewSize.tocFollowBottom) {
      return;
    }
    final target = (middle - view * EgeonPreviewSize.tocFollowAnchor).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - at).abs() < 0.5) return;
    _aim = target;
    unawaited(
      _scroll
          .animateTo(
            target,
            duration: EgeonMotion.follow,
            curve: EgeonMotion.followCurve,
          )
          .whenComplete(() {
            if (_aim == target) _aim = null;
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.caption.copyWith(fontWeight: FontWeight.w400);
    final padding = EgeonPreviewSize.tocPadding;
    return Container(
      key: const ValueKey('preview-toc'),
      width: EgeonPreviewSize.toc,
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.lineSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              padding.left + EgeonPreviewSize.tocMark,
              padding.top,
              padding.right,
              EgeonSpace.s3,
            ),
            child: Text(
              'Neste documento',
              style: style.copyWith(
                color: c.textMuted,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scroll,
              padding: EdgeInsets.fromLTRB(
                padding.left,
                0,
                padding.right,
                padding.bottom,
              ),
              itemExtent: _extent,
              itemCount: _shown.length,
              itemBuilder: (context, row) {
                final (i, s) = _shown[row];
                return Align(
                  alignment: Alignment.topCenter,
                  child: _TocItem(
                    index: i,
                    section: s,
                    depth: s.level - _top,
                    current: widget.current,
                    style: style,
                    onJump: _press,
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Uma linha do índice: 28 de altura, recuo por nível, a marca à esquerda na
/// seção da leitura e o título inteiro no tooltip quando não cabe. Só ela
/// reconstrói quando deixa de ser (ou passa a ser) a seção da leitura.
class _TocItem extends StatefulWidget {
  const _TocItem({
    required this.index,
    required this.section,
    required this.depth,
    required this.current,
    required this.style,
    required this.onJump,
  });

  final int index;
  final PreviewSection section;
  final int depth;
  final ValueNotifier<int> current;
  final TextStyle style;
  final ValueChanged<int> onJump;

  @override
  State<_TocItem> createState() => _TocItemState();
}

class _TocItemState extends State<_TocItem> {
  late bool _current = widget.current.value == widget.index;

  @override
  void initState() {
    super.initState();
    widget.current.addListener(_changed);
  }

  @override
  void didUpdateWidget(_TocItem old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      old.current.removeListener(_changed);
      widget.current.addListener(_changed);
    }
    _current = widget.current.value == widget.index;
  }

  @override
  void dispose() {
    widget.current.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final now = widget.current.value == widget.index;
    if (now != _current) setState(() => _current = now);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final section = widget.section;
    final depth = widget.depth;
    return Pressable(
      key: ValueKey('toc-${widget.index}'),
      onPressed: () => widget.onJump(widget.index),
      builder: (context, p) {
        final text = widget.style.copyWith(
          color: _current || p.hovered
              ? c.textPrimary
              : depth > 0
              ? c.textMuted
              : c.textSecondary,
          fontWeight: _current ? FontWeight.w500 : FontWeight.w400,
        );
        return SizedBox(
          height: EgeonEditorSize.row,
          child: Row(
            children: [
              Container(
                key: _current ? const ValueKey('toc-current') : null,
                width: EgeonSpace.s05,
                height: EgeonSpace.s4,
                decoration: BoxDecoration(
                  color: _current ? c.accent : EgeonColors.clear,
                  borderRadius: BorderRadius.circular(EgeonSpace.s05),
                ),
              ),
              SizedBox(
                width:
                    EgeonPreviewSize.tocMark -
                    EgeonSpace.s05 +
                    depth * EgeonPreviewSize.tocIndent,
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final label = Text(
                      section.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text,
                    );
                    // O corte só se mede com o mouse em cima: medir cada
                    // linha a cada quadro custava mais que o índice inteiro.
                    if (!p.hovered) return label;
                    final painter = TextPainter(
                      text: TextSpan(text: section.title, style: text),
                      maxLines: 1,
                      textDirection: Directionality.of(context),
                      textScaler: MediaQuery.textScalerOf(context),
                    )..layout(maxWidth: box.maxWidth);
                    final cut = painter.didExceedMaxLines;
                    painter.dispose();
                    return cut
                        ? Tooltip(message: section.title, child: label)
                        : label;
                  },
                ),
              ),
              if (section.question)
                Padding(
                  padding: const EdgeInsets.only(left: EgeonSpace.s2),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: c.attention,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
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
