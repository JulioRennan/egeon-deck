import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/time_ago.dart';
import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/code_editor.dart';
import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_preview.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import '../../../preview/domain/errors/preview_error.dart';
import '../../../preview/presentation/cubit/preview_review_cubit.dart';
import '../../../preview/presentation/widgets/preview_comment_box.dart';
import '../../../preview/presentation/widgets/preview_review_bar.dart';
import '../../../preview/presentation/widgets/review_failure.dart';
import '../../../preview/presentation/widgets/review_notes.dart';
import '../../domain/entities/file_document.dart';
import '../cubit/file_cubit.dart';
import '../cubit/file_syntax_cubit.dart';
import '../cubit/files_cubit.dart';
import 'file_status_bar.dart';
import 'ask_change_pill.dart';
import 'files_actions.dart';
import 'files_rows.dart';

/// A barra de status antes de o controlador do texto existir.
const Listenable _none = _Never();

class _Never implements Listenable {
  const _Never();

  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

/// O arquivo da aba ativa de um grupo: a trilha do caminho, o código e a barra
/// de status. Cria e cuida do texto da tela; quem guarda o não salvo é o
/// [FileCubit].
class FileEditor extends StatefulWidget {
  const FileEditor({required this.full, required this.focused, super.key});

  /// Na tela inteira: código 14/22 e a linha nova com fundo verde.
  final bool full;

  /// O grupo deste editor é o que tem foco.
  final bool focused;

  @override
  State<FileEditor> createState() => _FileEditorState();
}

class _FileEditorState extends State<FileEditor> {
  CodeEditorController? _controller;
  int _revision = 0;

  /// O último texto que a tela deu ao cubit: o estado que volta com ele não
  /// precisa ser comparado com o da tela.
  String? _sentText;
  final _focus = FocusNode(debugLabel: 'file-editor');
  StreamSubscription<FileReveal>? _reveals;
  StreamSubscription<void>? _saves;
  StreamSubscription<PreviewError>? _failures;
  StreamSubscription<PreviewReviewState>? _reviews;
  var _writing = false;

  /// Os pedidos do arquivo, juntados e enviados.
  var _asked = 0;

  FileCubit get _file => context.read<FileCubit>();

  @override
  void initState() {
    super.initState();
    _reveals = context.read<FilesCubit>().reveals.listen((r) {
      if (r.path == _file.path) _reveal(r.line);
    });
    _saves = context.read<FilesCubit>().saves.listen((_) {
      if (widget.focused) unawaited(_file.save());
    });
    final review = context.read<PreviewReviewCubit>();
    _asked = review.state.pending.length + review.state.sent.length;
    _failures = review.failures.listen((error) {
      if (mounted) showReviewFailure(context, error);
    });
    // Fechada a caixa, o teclado volta ao código.
    _reviews = review.stream.listen((state) {
      final writing = state.writing != null;
      final asked = state.pending.length + state.sent.length;
      if (_writing && !writing && mounted) {
        // O pedido foi feito: a seleção já serviu. Cancelar a mantém.
        if (asked > _asked) _controller?.clearSelection();
        _focus.requestFocus();
      }
      _writing = writing;
      // O envio conta antes de a caixa fechar.
      if (!writing) _asked = asked;
    });
    _sync(_file.state);
    if (_controller case final controller?) {
      _color(_file.state, controller.text);
    }
  }

  /// O texto da tela ([text]) ou o documento mudou: as cores dele, com as
  /// trocas desde a última vez.
  void _color(FileState state, String text) {
    final document = state.document;
    final controller = _controller;
    if (document == null || controller == null) return;
    context.read<FileSyntaxCubit>().show(
      document,
      text,
      clean: state is FileClean,
      edits: controller.takeEdits(),
      lines: controller.lines,
    );
  }

  @override
  void dispose() {
    unawaited(_reveals?.cancel());
    unawaited(_saves?.cancel());
    unawaited(_failures?.cancel());
    unawaited(_reviews?.cancel());
    _controller?.removeListener(_onEdit);
    _controller?.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reveal(int line) {
    final controller = _controller;
    if (controller == null) return;
    context.read<FilesCubit>().revealed(_file.path);
    controller.revealLine(line);
    _focus.requestFocus();
  }

  /// Traz o texto do cubit para a tela: na primeira vez cria o controlador;
  /// depois, só quando o texto veio de fora (recarregou do disco).
  void _sync(FileState state) {
    final text = state.text;
    if (text == null || identical(text, _sentText)) return;
    final controller = _controller;
    if (controller == null) {
      final created = CodeEditorController(text)..addListener(_onEdit);
      _controller = created;
      // Fora da construção: as marcas que andarem avisam outras telas.
      WidgetsBinding.instance.addPostFrameCallback((_) => _carry());
      _revision = created.textRevision;
      final line = context.read<FilesCubit>().takeReveal(_file.path);
      if (line != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _reveal(line);
        });
      }
      return;
    }
    if (controller.text != text) {
      controller.replaceText(text);
      _revision = controller.textRevision;
      _carry();
    }
  }

  void _onEdit() {
    final controller = _controller!;
    if (controller.textRevision != _revision) {
      _revision = controller.textRevision;
      final text = _sentText = controller.text;
      _file.edit(text);
      _color(_file.state, text);
      _carry();
    }
  }

  /// As marcas dos pedidos andam com o texto.
  void _carry() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    context.read<PreviewReviewCubit>().carry(controller.lines);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<FileCubit, FileState>(
      // O texto que a própria tela digitou já está nela; só o que veio de fora
      // (recarregou) e o documento novo do core passam daqui.
      listenWhen: (a, b) =>
          !identical(a.text, b.text) || !identical(a.document, b.document),
      listener: (context, state) {
        final created = _controller == null;
        _sync(state);
        if (created && _controller != null) setState(() {});
        final controller = _controller;
        if (controller != null && !identical(state.text, _sentText)) {
          _color(state, controller.text);
        }
      },
      // Digitar não reconstrói o editor: o texto mora no controlador.
      buildWhen: (a, b) =>
          a.runtimeType != b.runtimeType || !identical(a.document, b.document),
      builder: (context, state) {
        final document = state.document;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Crumb(path: _file.path, last: document?.last),
            if (state is FileConflicted)
              Padding(
                padding: const EdgeInsets.all(EgeonSpace.s2),
                child: NoticeBanner(
                  tone: BannerTone.attention,
                  action: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: EgeonSpace.s2,
                    children: [
                      Button(
                        key: const ValueKey('file-reload'),
                        label: 'Recarregar',
                        size: ButtonSize.sm,
                        kind: ButtonKind.ghost,
                        onPressed: _file.reload,
                      ),
                      Button(
                        key: const ValueKey('file-keep-mine'),
                        label: 'Manter o meu',
                        size: ButtonSize.sm,
                        onPressed: _file.keepMine,
                      ),
                    ],
                  ),
                  child: const Text(
                    'O arquivo mudou no disco e você tem edição não salva.',
                  ),
                ),
              ),
            Expanded(child: _body(state)),
            ListenableBuilder(
              listenable: _controller ?? _none,
              builder: (context, _) => FileStatusBar(
                cursor: _controller?.cursor,
                selected: _controller?.selectedLines,
                language: document?.language,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _body(FileState state) {
    final c = context.eg;
    switch (state) {
      case FileLoading():
        return const SizedBox();
      case FileMissing():
        return _Message(
          'O arquivo foi apagado.',
          action: Button(
            key: const ValueKey('file-close-missing'),
            label: 'Fechar a aba',
            size: ButtonSize.sm,
            onPressed: () => context.read<FilesCubit>().forget(_file.path),
          ),
        );
      case FileBinary():
        return const _Message('O arquivo é binário: não abre aqui.');
      case FileTooLarge():
        return const _Message(
          'O arquivo é grande demais para abrir aqui (mais de 2 MiB).',
        );
      case FileClean() || FileDirty() || FileSaving() || FileConflicted():
    }
    final controller = _controller;
    final document = state.document!;
    if (controller == null) return const SizedBox();
    final type = widget.full
        ? EgeonEditorType.codeFull
        : EgeonEditorType.codeSide;
    return CallbackShortcuts(
      bindings: {
        editorActivator(LogicalKeyboardKey.keyS): () => unawaited(_file.save()),
      },
      child: ColoredBox(
        color: c.obsidian,
        child: BlocBuilder<FileSyntaxCubit, FileSyntaxState>(
          builder: (context, syntax) => _LockHint(
            agent: document.lockedBy,
            child: BlocBuilder<PreviewReviewCubit, PreviewReviewState>(
              builder: (context, review) => _code(
                document,
                controller,
                type,
                syntax: syntax,
                review: review,
                locked: state.locked,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// O código com os pedidos por cima (decisão 125): as linhas marcadas, a
  /// etiqueta de cada um, a caixa aberta e a barra da revisão.
  Widget _code(
    FileDocument document,
    CodeEditorController controller,
    TextStyle type, {
    required FileSyntaxState syntax,
    required PreviewReviewState review,
    required bool locked,
  }) {
    final c = context.eg;
    final cubit = context.read<PreviewReviewCubit>();
    final draft = review.writing;
    final marks = <({int from, int to, Color color})>[
      if (draft != null)
        (from: draft.from, to: draft.to, color: c.editorSelection),
      for (final p in review.pending)
        (from: p.from, to: p.to, color: c.previewMark),
      for (final s in review.sent)
        if (reviewTint(c, s) case final color?)
          (from: s.from, to: s.to, color: color),
    ];
    Color? band(int line) {
      for (final m in marks) {
        if (line >= m.from && line <= m.to) return m.color;
      }
      return widget.full && document.authorOf(line) != null
          ? c.editorNewLine
          : null;
    }

    final last = controller.lines.length;
    int at(int line) => line.clamp(1, last);
    final noted = {
      for (final p in review.pending) at(p.from),
      for (final s in review.sent) at(s.from),
    };
    return Stack(
      children: [
        Positioned.fill(
          child: CodeEditorView(
            key: ValueKey('code-${_file.path}'),
            controller: controller,
            focusNode: _focus,
            language: document.language,
            readOnly: locked,
            fontSize: type.fontSize!,
            lineHeight: type.fontSize! * type.height!,
            highlights: syntax.highlights,
            barColor: (line) => switch (document.authorOf(line)) {
              final node? => agentColor(c, node),
              null => null,
            },
            lineColor: widget.full || marks.isNotEmpty ? band : null,
            selectionOverlay: draft != null
                ? null
                : (lines) => AskChangePill(
                    onPressed: () {
                      cubit
                        ..author(
                          _authorIn(document, lines) ?? document.last?.node,
                        )
                        ..start(ReviewDraft.lines(lines.from, lines.to));
                    },
                  ),
            panel: draft == null
                ? null
                : (
                    lines: (from: draft.from, to: draft.to),
                    child: SizedBox(
                      width: EgeonPreviewSize.commentWidth,
                      child: PreviewCommentBox(
                        key: ObjectKey(draft.id),
                        draft: draft,
                        state: review,
                      ),
                    ),
                  ),
            notes: [
              for (final line in noted)
                (
                  line: line,
                  child: ReviewNotes(
                    pending: [
                      for (final (i, p) in review.pending.indexed)
                        if (at(p.from) == line) (i + 1, p),
                    ],
                    sent: [
                      for (final s in review.sent)
                        if (at(s.from) == line) s,
                    ],
                    onReopen: cubit.reopen,
                    onDismiss: cubit.dismiss,
                    onTalkTo: FilesActions.maybeOf(context)?.onTalkTo,
                  ),
                ),
            ],
          ),
        ),
        if (review.pending.isNotEmpty && review.agent != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: EgeonSpace.s3,
            child: Center(
              child: PreviewReviewBar(
                state: review,
                onShow: (comment) {
                  controller.revealLine(comment.from);
                  cubit.reopen(comment);
                },
              ),
            ),
          ),
      ],
    );
  }

  static String? _authorIn(FileDocument document, LineRange lines) {
    for (var l = lines.from; l <= lines.to; l++) {
      if (document.authorOf(l) case final node?) return node;
    }
    return null;
  }
}

/// Com um agente editando o arquivo, a aba não aceita texto (decisão 94). Nada
/// fica escrito na tela: o aviso só aparece para quem tenta digitar.
class _LockHint extends StatefulWidget {
  const _LockHint({required this.agent, required this.child});

  final String? agent;
  final Widget child;

  @override
  State<_LockHint> createState() => _LockHintState();
}

class _LockHintState extends State<_LockHint> {
  static const _quiet = Duration(seconds: 4);
  DateTime? _said;

  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    final agent = widget.agent;
    final typed = event.character;
    final keys = HardwareKeyboard.instance;
    if (agent == null ||
        event is! KeyDownEvent ||
        typed == null ||
        typed.isEmpty ||
        keys.isMetaPressed ||
        keys.isControlPressed) {
      return KeyEventResult.ignored;
    }
    final now = DateTime.now();
    final said = _said;
    if (said == null || now.difference(said) > _quiet) {
      _said = now;
      showToast(context, title: '$agent está editando este arquivo');
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) => Focus(
    canRequestFocus: false,
    skipTraversal: true,
    onKeyEvent: _onKey,
    child: widget.child,
  );
}

/// "src › checkout › cart.ts  editado por claude há 2 min".
class _Crumb extends StatelessWidget {
  const _Crumb({required this.path, required this.last});

  final String path;
  final FileTouch? last;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final parts = path.split('/');
    final style = EgeonType.caption.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w400,
    );
    final last = this.last;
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
                color: c.textSecondary,
              ),
            ),
          ],
          Text(parts.last, style: style.copyWith(color: c.textPrimary)),
          if (last != null)
            Flexible(
              child: Padding(
                padding: const EdgeInsets.only(left: EgeonSpace.s2),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: last.kind == TouchKind.edit
                            ? 'editado por '
                            : 'lido por ',
                      ),
                      TextSpan(
                        text: last.node,
                        style: TextStyle(color: agentColor(c, last.node)),
                      ),
                      TextSpan(text: ' ${timeAgo(last.at)}'),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: style.copyWith(color: c.textMuted),
                ),
              ),
            ),
          if (opensInPreview(path)) ...[
            const Spacer(),
            IconButton(
              key: const ValueKey('file-open-preview'),
              icon: EgIcons.eye,
              tooltip: 'Abrir prévia',
              shortcut: appShortcutLabel('V', shift: true),
              compact: true,
              // O mesmo do ⌘⇧V: a prévia no lugar do texto.
              onPressed: () => context.read<FilesCubit>().togglePreview(),
            ),
          ],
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
