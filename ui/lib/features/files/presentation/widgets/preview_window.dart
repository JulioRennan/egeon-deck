import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/markdown_reader/markdown_reader.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import '../cubit/file_cubit.dart';
import '../cubit/file_syntax_cubit.dart';
import '../cubit/files_cubit.dart';
import '../cubit/markdown_preview_cubit.dart';
import 'editor_tab_chip.dart';
import 'file_editor.dart';
import 'web_preview.dart';

/// A janela de prévia (decisão 101): o que o agente abriu com `egeon
/// preview`, no painel da direita, só com as abas dela e o conteúdo — sem o
/// trilho, a árvore, a busca nem os grupos do editor, que fica guardado como
/// estava. O markdown segue a escrita do agente (decisão 100); comentar é no
/// editor, pelo botão do cabeçalho.
class PreviewWindow extends StatelessWidget {
  const PreviewWindow({super.key});

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final files = context.read<FilesCubit>();
    final window = context.select((FilesCubit f) => f.layout.preview);
    final active = window.active;
    return ColoredBox(
      key: const ValueKey('preview-window'),
      color: c.obsidian,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WindowTabs(window: window),
          Expanded(
            child: switch (active == null ? null : EditorTab.of(active)) {
              null => const SizedBox.shrink(),
              PreviewTab(:final path) when isHtmlPath(path) => WebTabView(
                key: ValueKey('window-web-$active'),
                tab: active!,
                url: active,
                file: path,
                inWindow: true,
              ),
              PreviewTab(:final path) => BlocProvider(
                key: ValueKey('window-preview-$path'),
                create: (_) => inject<MarkdownPreviewCubit>((
                  workbenchId: files.workbenchId,
                  path: path,
                )),
                child: _WindowMarkdown(tab: active!),
              ),
              WebTab(:final url) => WebTabView(
                key: ValueKey('window-web-$url'),
                tab: url,
                url: url,
                inWindow: true,
              ),
              FileTab(:final path) => MultiBlocProvider(
                key: ValueKey('window-file-$path'),
                providers: [
                  BlocProvider(
                    create: (_) => inject<FileCubit>((
                      workbenchId: files.workbenchId,
                      path: path,
                    )),
                  ),
                  BlocProvider(
                    create: (_) => inject<FileSyntaxCubit>((
                      workbenchId: files.workbenchId,
                      path: path,
                    )),
                  ),
                ],
                child: const FileEditor(full: false, focused: true),
              ),
            },
          ),
        ],
      ),
    );
  }
}

/// As abas da janela, com o risco na cor do agente que abriu cada uma, e à
/// direita o que leva a aba ativa ao editor.
class _WindowTabs extends StatelessWidget {
  const _WindowTabs({required this.window});

  final EditorGroup window;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final files = context.read<FilesCubit>();
    final active = window.active;
    final tab = active == null ? null : EditorTab.of(active);
    return Container(
      height: EgeonEditorSize.tabBar,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (final t in window.tabs)
                  EditorTabChip(
                    key: ValueKey('window-tab-$t'),
                    path: t,
                    active: t == active,
                    unsaved: false,
                    agent: files.openerOf(t),
                    onPressed: () => files.showPreview(t),
                    onClose: () => files.closePreview(t),
                  ),
              ],
            ),
          ),
          // O markdown abre no editor como texto ou como a prévia dele, que é
          // onde se comenta; a web, como aba web do editor.
          if (tab case PreviewTab(:final path) when isMarkdownPath(path))
            IconButton(
              key: const ValueKey('window-comment'),
              icon: EgIcons.message,
              tooltip: 'Comentar no editor',
              compact: true,
              onPressed: () => files.openInEditor(active!),
            ),
          if (tab != null)
            IconButton(
              key: const ValueKey('window-open-editor'),
              icon: EgIcons.external,
              tooltip: 'Abrir no editor',
              compact: true,
              onPressed: () => files.openInEditor(switch (tab) {
                PreviewTab(:final path) => path,
                _ => active!,
              }),
            ),
          const SizedBox(width: EgeonSpace.s1),
        ],
      ),
    );
  }
}

/// O markdown da aba: o leitor de commons seguindo a escrita, sem revisão.
class _WindowMarkdown extends StatefulWidget {
  const _WindowMarkdown({required this.tab});

  final String tab;

  @override
  State<_WindowMarkdown> createState() => _WindowMarkdownState();
}

class _WindowMarkdownState extends State<_WindowMarkdown> {
  final _reader = MarkdownReaderController(follow: true);

  @override
  void dispose() {
    _reader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final files = context.read<FilesCubit>();
    return BlocBuilder<MarkdownPreviewCubit, MarkdownPreviewState>(
      builder: (context, state) => switch (state) {
        PreviewLoading() => const SizedBox.shrink(),
        PreviewMissing() => _Message(
          'O arquivo foi apagado.',
          action: Button(
            key: const ValueKey('window-close-missing'),
            label: 'Fechar a aba',
            size: ButtonSize.sm,
            onPressed: () => files.closePreview(widget.tab),
          ),
        ),
        PreviewUnreadable() => const _Message(
          'O arquivo não tem texto para mostrar.',
        ),
        PreviewShown(:final document) => MarkdownReader(
          document: document,
          controller: _reader,
        ),
      },
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s3,
        children: [
          Text(text, style: EgeonType.small.copyWith(color: c.textMuted)),
          ?action,
        ],
      ),
    );
  }
}
