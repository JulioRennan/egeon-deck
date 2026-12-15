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
  final _viewport = GlobalKey();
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

  /// A seção do topo da leitura: o último título que já subiu.
  void _track() {
    final viewport = _viewport.currentContext?.findRenderObject();
    if (viewport == null) return;
    var current = 0;
    for (final (i, s) in widget.shown.sections.indexed) {
      final box = _headings[s.block]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final y = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (y <= 48) current = i;
    }
    _current.value = current;
  }

  void _jump(int section) {
    final key = _headings[widget.shown.sections[section].block];
    final target = key?.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        duration: EgeonMotion.base,
        curve: Curves.easeOut,
      ),
    );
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
    final reading = Listener(
      onPointerDown: (_) => _pressed(),
      onPointerUp: (_) => _lifted(released: true),
      onPointerCancel: (_) => _lifted(released: false),
      child: SelectableRegion(
        key: _region,
        focusNode: _selection,
        selectionControls: emptyTextSelectionControls,
        onSelectionChanged: (content) => _selected = content?.plainText ?? '',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, b) in shown.blocks.indexed) ...[
              SelectionListener(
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
                  mark: draft?.marks[i],
                  onComment: () => _commentBlock(i),
                ),
              ),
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
                Expanded(
                  child: SingleChildScrollView(
                    key: _viewport,
                    controller: _scroll,
                    child: Padding(
                      key: const ValueKey('preview-reading'),
                      // O marcador ocupa os 30 da esquerda de cada bloco.
                      padding: EgeonPreviewSize.readPadding.copyWith(
                        left:
                            EgeonPreviewSize.readPadding.left -
                            EgeonPreviewSize.markerOffset,
                      ),
                      child: reading,
                    ),
                  ),
                ),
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
    required this.mark,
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
  final MdMark? mark;
  final VoidCallback onComment;

  @override
  State<_BlockRow> createState() => _BlockRowState();
}

class _BlockRowState extends State<_BlockRow> {
  var _hover = false;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final block = widget.block;
    final commentable = widget.canComment && block is! MdRule;
    final Widget? marker = switch ((widget.pending, widget.sent, _hover)) {
      (final n, _, _) when n > 0 => _Marker(
        key: const ValueKey('marker-count'),
        background: c.accentSoft,
        child: Text('$n', style: EgeonEditorType.tag.copyWith(color: c.accent)),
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
                mark: widget.mark,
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
  final _text = TextEditingController();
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
  final _items = <int, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    widget.current.addListener(_follow);
  }

  @override
  void didUpdateWidget(_Toc old) {
    super.didUpdateWidget(old);
    if (old.current != widget.current) {
      old.current.removeListener(_follow);
      widget.current.addListener(_follow);
    }
  }

  @override
  void dispose() {
    widget.current.removeListener(_follow);
    _scroll.dispose();
    super.dispose();
  }

  /// Índice maior que a tela: a seção da leitura fica à vista nele, com o
  /// menor rolar possível.
  void _follow() {
    final box = _items[widget.current.value]?.currentContext
        ?.findRenderObject();
    if (box is! RenderBox || !box.attached || !_scroll.hasClients) return;
    final viewport = RenderAbstractViewport.of(box);
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final bottom = viewport.getOffsetToReveal(box, 1).offset;
    final now = _scroll.offset;
    final target = now > top ? top : (now < bottom ? bottom : now);
    if (target == now) return;
    unawaited(
      _scroll.animateTo(
        target,
        duration: EgeonMotion.base,
        curve: Curves.easeOut,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.caption.copyWith(fontWeight: FontWeight.w400);
    final shown = [
      for (final (i, s) in widget.sections.indexed)
        if (s.level <= 3) (i, s),
    ];
    // O nível mais alto do documento é a margem; cada nível abaixo recua.
    final top = shown.fold<int>(
      6,
      (low, e) => e.$2.level < low ? e.$2.level : low,
    );
    return Container(
      key: const ValueKey('preview-toc'),
      width: EgeonPreviewSize.toc,
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c.lineSubtle)),
      ),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: EgeonPreviewSize.tocPadding,
        child: ValueListenableBuilder(
          valueListenable: widget.current,
          builder: (context, at, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: EgeonSpace.s1,
            children: [
              Padding(
                padding: const EdgeInsets.only(
                  left: EgeonPreviewSize.tocMark,
                  bottom: EgeonSpace.s2,
                ),
                child: Text(
                  'Neste documento',
                  style: style.copyWith(
                    color: c.textMuted,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              for (final (i, s) in shown)
                _TocItem(
                  key: _items.putIfAbsent(i, GlobalKey.new),
                  index: i,
                  section: s,
                  depth: s.level - top,
                  current: i == at,
                  style: style,
                  onJump: widget.onJump,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Uma linha do índice: 28 de altura, recuo por nível, a marca à esquerda na
/// seção da leitura e o título inteiro no tooltip quando não cabe.
class _TocItem extends StatelessWidget {
  const _TocItem({
    required this.index,
    required this.section,
    required this.depth,
    required this.current,
    required this.style,
    required this.onJump,
    super.key,
  });

  final int index;
  final PreviewSection section;
  final int depth;
  final bool current;
  final TextStyle style;
  final ValueChanged<int> onJump;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      key: ValueKey('toc-$index'),
      onPressed: () => onJump(index),
      builder: (context, p) {
        final text = style.copyWith(
          color: current || p.hovered
              ? c.textPrimary
              : depth > 0
              ? c.textMuted
              : c.textSecondary,
          fontWeight: current ? FontWeight.w500 : FontWeight.w400,
        );
        return SizedBox(
          height: EgeonEditorSize.row,
          child: Row(
            children: [
              Container(
                key: current ? const ValueKey('toc-current') : null,
                width: EgeonSpace.s05,
                height: EgeonSpace.s4,
                decoration: BoxDecoration(
                  color: current ? c.accent : EgeonColors.clear,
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
