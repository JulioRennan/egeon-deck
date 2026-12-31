import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../core/adapters/injector.dart';
import '../../domain/errors/files_error.dart';
import '../../domain/entities/editor_layout.dart';
import '../cubit/changes_cubit.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_palette_cubit.dart';
import '../cubit/files_pane_cubit.dart';
import '../cubit/files_tree_cubit.dart';
import '../widgets/close_file_tab.dart';
import '../widgets/files_actions.dart';
import '../widgets/files_rail.dart';
import 'files_palette_page.dart';

/// O que cada atalho do [FilesScope] faz.
enum FilesKey { side, search, palette, split, preview }

/// Os arquivos de uma bancada para o que vier embaixo (o canvas, o chat, a
/// tela inteira): o quadro, a árvore e a lateral, os atalhos (⌘⇧E, ⌘P, ⌘⇧F,
/// ⌘\) e o aviso das recusas do core.
class FilesScope extends StatelessWidget {
  const FilesScope({
    required this.workbenchId,
    required this.child,
    this.full = false,
    this.onShowChat,
    this.onShowBeside,
    super.key,
  });

  final String workbenchId;
  final Widget child;

  /// Na tela inteira o ⌘⇧E mostra o Explorador em vez de abrir o painel.
  final bool full;

  /// Leva a bancada ao chat: o "Ver turno na conversa" e o sinal de um
  /// pedido.
  final VoidCallback? onShowChat;

  /// Na tela inteira, um agente abriu uma aba (decisão 100): a bancada sai
  /// dela para o canvas ou o chat, com o editor no painel ao lado.
  final VoidCallback? onShowBeside;

  /// Os atalhos do escopo. As teclas com Ctrl+Shift fora do macOS estão em
  /// `appCtrlShiftKeys`, para o terminal focado deixá-las passar.
  @visibleForTesting
  static Map<ShortcutActivator, FilesKey> get activators => {
    appActivator(LogicalKeyboardKey.keyE, shift: true): FilesKey.side,
    appActivator(LogicalKeyboardKey.keyF, shift: true): FilesKey.search,
    editorActivator(LogicalKeyboardKey.keyP, repeats: false): FilesKey.palette,
    appActivator(LogicalKeyboardKey.backslash): FilesKey.split,
    // Fora do macOS é Ctrl+Shift+V, que o terminal focado consome (é o colar
    // dele): fica de fora do `appCtrlShiftKeys` de propósito.
    appActivator(LogicalKeyboardKey.keyV, shift: true): FilesKey.preview,
  };

  /// O ⌘P a partir de um botão (o "Ir para arquivo" da lateral).
  static void openPalette(BuildContext context) =>
      context.findAncestorStateOfType<_FilesKeysState>()?._openPalette();

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    key: ValueKey('files-$workbenchId'),
    providers: [
      BlocProvider(create: (_) => inject<FilesCubit>(workbenchId)),
      BlocProvider(create: (_) => inject<FilesTreeCubit>(workbenchId)),
      BlocProvider(create: (_) => FilesPaneCubit()),
      BlocProvider(create: (_) => inject<ChangesCubit>(workbenchId)),
    ],
    child: Builder(
      builder: (context) {
        final files = context.read<FilesCubit>();
        return FilesActions(
          onTalkTo: (node) {
            files.talkTo(node);
            onShowChat?.call();
          },
          onShowTurn: (message) {
            files.showTurn(message);
            onShowChat?.call();
          },
          child: _FilesKeys(
            full: full,
            onShowBeside: onShowBeside,
            child: child,
          ),
        );
      },
    ),
  );
}

class _FilesKeys extends StatefulWidget {
  const _FilesKeys({
    required this.full,
    required this.onShowBeside,
    required this.child,
  });

  final bool full;
  final VoidCallback? onShowBeside;
  final Widget child;

  @override
  State<_FilesKeys> createState() => _FilesKeysState();
}

class _FilesKeysState extends State<_FilesKeys> {
  StreamSubscription<FilesError>? _failures;
  StreamSubscription<String>? _opened;
  StreamSubscription<void>? _asked;
  Layer? _palette;

  @override
  void initState() {
    super.initState();
    // O modo Arquivos põe o editor na tela: o quadro precisa estar assinado.
    context.read<FilesCubit>().showFull(widget.full);
    _opened = context.read<FilesCubit>().openedByAgent.listen((_) {
      if (mounted && widget.full) widget.onShowBeside?.call();
    });
    // Abrir um arquivo, de onde for, tira o diff da frente dele.
    _asked = context.read<FilesCubit>().opened.listen((_) {
      if (mounted) context.read<ChangesCubit>().dismiss();
    });
    _failures = context.read<FilesCubit>().failures.listen((error) {
      if (!mounted) return;
      showToast(
        context,
        tone: ToastTone.danger,
        title: 'Não deu certo',
        description: switch (error) {
          FilesRefused(:final message) ||
          FilesConflict(:final message) => message,
          FilesOffline() => 'O app perdeu a conexão com o core.',
          // Só o pedido das cores a vê, e ele mesmo manda o texto de novo.
          FilesResync() => 'O core pediu o texto inteiro da aba de novo.',
        },
      );
    });
  }

  @override
  void didUpdateWidget(_FilesKeys old) {
    super.didUpdateWidget(old);
    if (old.full != widget.full) _files.showFull(widget.full);
  }

  @override
  void dispose() {
    unawaited(_failures?.cancel());
    unawaited(_opened?.cancel());
    unawaited(_asked?.cancel());
    _palette?.close();
    super.dispose();
  }

  FilesCubit get _files => context.read<FilesCubit>();

  void _toggleSide() {
    if (widget.full) {
      context.read<FilesPaneCubit>().show(FilesPane.explorer);
      return;
    }
    _files.toggleSide();
  }

  void _search() {
    if (!widget.full) _files.setSide(true);
    context.read<FilesPaneCubit>().show(FilesPane.search);
  }

  void _openPalette() {
    if (_palette?.isOpen ?? false) return;
    _palette = showFilesPalette(
      context,
      onCommand: _command,
      onClosed: () => _palette = null,
    );
  }

  void _command(PaletteCommand command) {
    final files = _files;
    switch (command) {
      case PaletteCommand.split:
        files.toggleSplit();
      case PaletteCommand.closeTab:
        final group = files.layout.focused;
        final path = files.layout.activePath;
        if (path != null) unawaited(closeFileTab(context, group, path));
      case PaletteCommand.toggleSide:
        _toggleSide();
      case PaletteCommand.search:
        _search();
      case PaletteCommand.history:
        files.toggleHistory();
      case PaletteCommand.save:
        files.requestSave();
      case PaletteCommand.preview:
        files.togglePreview();
      case PaletteCommand.web:
        files.open(EditorTab.blankWeb);
    }
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {
      for (final MapEntry(:key, :value) in FilesScope.activators.entries)
        key: switch (value) {
          FilesKey.side => _toggleSide,
          FilesKey.search => _search,
          FilesKey.palette => _openPalette,
          FilesKey.split => () => _files.toggleSplit(),
          FilesKey.preview => () => _files.togglePreview(),
        },
    },
    child: widget.child,
  );
}
