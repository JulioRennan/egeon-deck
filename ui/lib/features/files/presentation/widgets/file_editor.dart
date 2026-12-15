import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/code_editor.dart';
import '../../../../commons/widgets/eg/banner.dart';
import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/glass_surface.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../core/domain/entities/file_quote.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/file_document.dart';
import '../cubit/file_cubit.dart';
import '../cubit/file_syntax_cubit.dart';
import '../cubit/files_cubit.dart';
import 'file_time.dart';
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
    }
  }

  void _onEdit() {
    final controller = _controller!;
    if (controller.textRevision != _revision) {
      _revision = controller.textRevision;
      final text = _sentText = controller.text;
      _file.edit(text);
      _color(_file.state, text);
    }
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
              builder: (context, _) => _StatusBar(
                cursor: _controller?.cursor,
                selected: _controller?.selectedLines,
                language: document?.language,
                lockedBy: document?.lockedBy,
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
          builder: (context, syntax) => CodeEditorView(
            key: ValueKey('code-${_file.path}'),
            controller: controller,
            focusNode: _focus,
            language: document.language,
            readOnly: state.locked,
            fontSize: type.fontSize!,
            lineHeight: type.fontSize! * type.height!,
            highlights: syntax.highlights,
            barColor: (line) => switch (document.authorOf(line)) {
              final node? => agentColor(c, node),
              null => null,
            },
            lineColor: widget.full
                ? (line) =>
                      document.authorOf(line) == null ? null : c.editorNewLine
                : null,
            selectionOverlay: (lines) => _QuotePill(
              path: _file.path,
              lines: lines,
              author: _authorIn(document, lines),
            ),
          ),
        ),
      ),
    );
  }

  static String? _authorIn(FileDocument document, LineRange lines) {
    for (var l = lines.from; l <= lines.to; l++) {
      if (document.authorOf(l) case final node?) return node;
    }
    return null;
  }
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
        ],
      ),
    );
  }
}

/// A barra de 28, mono: "⎇ deck-frete · L 16, C 3 · 3 linhas · TypeScript";
/// travado, "somente leitura enquanto claude edita" à direita.
class _StatusBar extends StatelessWidget {
  const _StatusBar({
    required this.cursor,
    required this.selected,
    required this.language,
    required this.lockedBy,
  });

  final ({int line, int column})? cursor;
  final LineRange? selected;
  final String? language;
  final String? lockedBy;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final branch = context.select((FilesCubit f) => f.state.board?.branch);
    final style = EgeonType.monoMeta.copyWith(
      color: c.textMuted,
      fontWeight: FontWeight.w400,
    );
    final cursor = this.cursor;
    final selected = this.selected;
    final lines = selected == null ? 0 : selected.to - selected.from + 1;
    final lockedBy = this.lockedBy;
    return Container(
      height: EgeonEditorSize.statusBar,
      padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s4),
      decoration: BoxDecoration(
        color: c.obsidian,
        border: Border(top: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        spacing: EgeonSpace.s4,
        children: [
          if (branch != null)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                EgIcon(
                  EgIcons.changes,
                  size: EgeonEditorSize.iconXs,
                  color: c.textMuted,
                ),
                Text(branch, style: style),
              ],
            ),
          if (cursor != null)
            Text(
              'L ${cursor.line}, C ${cursor.column}'
              '${lines > 1 ? ' · $lines linhas' : ''}',
              style: style,
            ),
          if (language != null) Text(languageLabel(language!), style: style),
          const Spacer(),
          if (lockedBy != null)
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(text: 'somente leitura enquanto '),
                  TextSpan(
                    text: lockedBy,
                    style: TextStyle(color: agentColor(c, lockedBy)),
                  ),
                  const TextSpan(text: ' edita'),
                ],
              ),
              key: const ValueKey('file-locked'),
              style: style,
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

/// A pastilha de vidro sob a seleção: "Citar no composer" · "Mandar para
/// claude".
class _QuotePill extends StatelessWidget {
  const _QuotePill({
    required this.path,
    required this.lines,
    required this.author,
  });

  final String path;
  final LineRange lines;
  final String? author;

  @override
  Widget build(BuildContext context) {
    final actions = FilesActions.maybeOf(context);
    final quote = FileQuote(path: path, from: lines.from, to: lines.to);
    final target = author ?? actions?.defaultAgent;
    final quoteIt = actions?.onQuote;
    final send = actions?.onSendTo;
    if (quoteIt == null && (send == null || target == null)) {
      return const SizedBox();
    }
    final c = context.eg;
    return GlassSurface(
      radius: EgeonRadius.lg,
      padding: const EdgeInsets.all(EgeonSpace.s1),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s05,
        children: [
          if (quoteIt != null)
            _PillButton(
              key: const ValueKey('quote-cite'),
              onPressed: () => quoteIt(quote),
              child: const Text('Citar no composer'),
            ),
          if (send != null && target != null)
            _PillButton(
              key: const ValueKey('quote-send'),
              onPressed: () => send(target, quote),
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Mandar para '),
                    TextSpan(
                      text: target,
                      style: TextStyle(color: agentColor(c, target)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PillButton extends StatelessWidget {
  const _PillButton({required this.onPressed, required this.child, super.key});

  final VoidCallback onPressed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Pressable(
      onPressed: onPressed,
      builder: (context, s) => Container(
        height: EgeonEditorSize.row,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: s.hovered ? EgeonColors.overlay6 : EgeonColors.clear,
          borderRadius: BorderRadius.circular(EgeonRadius.sm),
        ),
        child: DefaultTextStyle.merge(
          style: EgeonType.small.copyWith(
            color: s.hovered ? c.textPrimary : c.textSecondary,
          ),
          child: child,
        ),
      ),
    );
  }
}
