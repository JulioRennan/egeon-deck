import '../../../../commons/widgets/file_type_icon.dart';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/utils/app_shortcut.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../commons/widgets/web_inspector_script.dart';
import '../../../../commons/widgets/web_surface.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_preview.dart';
import '../../../../theme/egeon_editor.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/editor_layout.dart';
import '../cubit/file_cubit.dart';
import '../cubit/file_syntax_cubit.dart';
import '../cubit/files_cubit.dart';
import '../cubit/files_session.dart';
import '../cubit/markdown_preview_cubit.dart';
import '../cubit/preview_review_cubit.dart';
import '../cubit/served_file_cubit.dart';
import '../cubit/web_preview_cubit.dart';
import '../cubit/web_width_cubit.dart';
import 'close_file_tab.dart';
import 'file_editor.dart';
import 'files_rows.dart';
import 'markdown_preview.dart';
import 'web_preview.dart';

/// Um grupo de editores: a faixa de abas de 36 (Dividir e Mais à direita) e o
/// arquivo da aba ativa. Clicar em qualquer parte dá o foco ao grupo.
class EditorGroupView extends StatelessWidget {
  const EditorGroupView({
    required this.index,
    required this.group,
    required this.focused,
    required this.full,
    super.key,
  });

  final int index;
  final EditorGroup group;
  final bool focused;
  final bool full;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final files = context.read<FilesCubit>();
    final active = group.active;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => files.focus(index),
      child: ColoredBox(
        color: c.obsidian,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TabStrip(index: index, group: group),
            Expanded(
              child: switch (active == null ? null : EditorTab.of(active)) {
                null => const _Empty(),
                FileTab(:final path) => MultiBlocProvider(
                  key: ValueKey('file-$path'),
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
                  child: FileEditor(full: full, focused: focused),
                ),
                PreviewTab(:final path) when isHtmlPath(path) => _web(
                  context,
                  tab: active!,
                  url: active,
                  file: path,
                ),
                PreviewTab(:final path) => MultiBlocProvider(
                  key: ValueKey('preview-$path'),
                  providers: [
                    BlocProvider(
                      create: (_) => inject<MarkdownPreviewCubit>((
                        workbenchId: files.workbenchId,
                        path: path,
                      )),
                    ),
                    BlocProvider(
                      create: (_) => inject<PreviewReviewCubit>((
                        workbenchId: files.workbenchId,
                        path: path,
                      )),
                    ),
                  ],
                  child: MarkdownPreview(path: path),
                ),
                WebTab(:final url) => _web(context, tab: url, url: url),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// A prévia web da aba [tab]: o endereço [url] ou o `.html` [file] da
/// bancada, servido pelo core (decisão 99). Sem página nativa (Windows,
/// Linux), o aviso que leva ao navegador: o endereço, ou a `url` do servidor.
Widget _web(
  BuildContext context, {
  required String tab,
  required String url,
  String? file,
}) {
  final files = context.read<FilesCubit>();
  if (!hasWebSurface) {
    if (file == null) {
      return WebUnavailable(key: ValueKey('web-$tab'), url: url);
    }
    return BlocProvider(
      key: ValueKey('web-$tab'),
      create: (_) =>
          inject<ServedFileCubit>((workbenchId: files.workbenchId, path: file)),
      child: BlocBuilder<ServedFileCubit, ServedFileState>(
        builder: (context, served) => switch (served) {
          ServedWaiting() => WebUnavailable(label: file),
          ServedReady(:final url) => WebUnavailable(url: url, label: file),
          ServedFailed(:final message) => WebUnavailable(
            label: file,
            failure: message,
          ),
        },
      ),
    );
  }
  // As cores lidas aqui, no build: o create não escuta o tema.
  final script = _inspector(context.eg);
  return MultiBlocProvider(
    key: ValueKey('web-$tab'),
    providers: [
      BlocProvider(
        create: (_) => inject<WebPreviewCubit>((
          workbenchId: files.workbenchId,
          url: url,
          script: script,
          opener: files.openerOf(url),
          file: file,
        )),
      ),
      BlocProvider(create: (_) => inject<WebWidthCubit>()),
    ],
    child: WebPreview(tab: tab),
  );
}

/// O script da página, nas cores do tema (decisão 98).
String _inspector(EgeonColors c) => webInspectorScript(
  outline: cssColor(c.pickLabel),
  label: cssColor(c.pickLabel),
  labelText: cssColor(c.pickLabelText),
  veil: cssColor(c.pickVeil),
);

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Center(
      child: Text(
        'Abra um arquivo pela árvore ou com ${editorShortcutLabel('P')}.',
        style: EgeonType.small.copyWith(color: c.textMuted),
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({required this.index, required this.group});

  final int index;
  final EditorGroup group;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final files = context.read<FilesCubit>();
    final board = context.select((FilesCubit f) => f.state.board);
    final session = inject<FilesSession>();
    return Container(
      height: EgeonEditorSize.tabBar,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.lineSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder(
              valueListenable: session.unsaved,
              builder: (context, _, _) {
                final dirty = session.dirty(files.workbenchId);
                return ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final path in group.tabs)
                      _Tab(
                        key: ValueKey('tab-$index-$path'),
                        path: path,
                        active: path == group.active,
                        unsaved: dirty.contains(path),
                        agent: switch (EditorTab.of(path).filePath) {
                          final file? => board?.touched[file]?.firstOrNull,
                          null => null,
                        },
                        onPressed: () => files.activate(index, path),
                        onClose: () => closeFileTab(context, index, path),
                      ),
                  ],
                );
              },
            ),
          ),
          IconButton(
            key: ValueKey('split-$index'),
            icon: EgIcons.split,
            tooltip: files.layout.split ? 'Juntar' : 'Dividir',
            shortcut: appShortcutLabel(r'\'),
            compact: true,
            onPressed: files.toggleSplit,
          ),
          Builder(
            builder: (context) => IconButton(
              key: ValueKey('more-$index'),
              icon: EgIcons.more,
              tooltip: 'Mais',
              compact: true,
              onPressed: group.active == null
                  ? null
                  : () => _more(context, group.active!),
            ),
          ),
          const SizedBox(width: EgeonSpace.s1),
        ],
      ),
    );
  }

  void _more(BuildContext context, String path) {
    final box = context.findRenderObject()! as RenderBox;
    final anchor = box.localToGlobal(Offset.zero) & box.size;
    showMenu(
      context,
      anchor: anchor,
      items: [
        MenuItem(
          'Copiar o caminho',
          icon: EgIcons.copy,
          onSelected: () => Clipboard.setData(
            ClipboardData(text: EditorTab.of(path).filePath ?? path),
          ),
        ),
        MenuItem(
          'Fechar as outras abas',
          onSelected: () async {
            for (final other in [...group.tabs]) {
              if (other == path || !context.mounted) continue;
              await closeFileTab(context, index, other);
            }
          },
        ),
        MenuItem(
          'Fechar a aba',
          icon: EgIcons.x,
          onSelected: () => closeFileTab(context, index, path),
        ),
      ],
    );
  }
}

/// Uma aba: ícone e nome; a ativa com fundo `graphite` e o risco de 2 em cima
/// na cor do agente que mexeu por último; o ponto quando não salvo; o ×.
class _Tab extends StatelessWidget {
  const _Tab({
    required this.path,
    required this.active,
    required this.unsaved,
    required this.agent,
    required this.onPressed,
    required this.onClose,
    super.key,
  });

  final String path;
  final bool active;
  final bool unsaved;
  final String? agent;
  final VoidCallback onPressed;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final agent = this.agent;
    return Pressable(
      onPressed: onPressed,
      semanticLabel: path,
      builder: (context, s) => Container(
        height: EgeonEditorSize.tabBar,
        padding: const EdgeInsets.only(left: EgeonSpace.s3, right: 6),
        decoration: BoxDecoration(
          color: active ? c.graphite : EgeonColors.clear,
          border: Border(
            right: BorderSide(color: c.lineSubtle),
            top: BorderSide(
              width: 2,
              color: active && agent != null
                  ? agentColor(c, agent)
                  : EgeonColors.clear,
            ),
          ),
        ),
        child: Row(
          spacing: EgeonSpace.s2,
          children: [
            switch (EditorTab.of(path)) {
              FileTab() => FileTypeIcon(path),
              PreviewTab() => EgIcon(
                EgIcons.eye,
                size: EgeonEditorSize.iconXs + 2,
                color: c.textSecondary,
              ),
              WebTab() => EgIcon(
                EgIcons.globe,
                size: EgeonEditorSize.iconXs + 2,
                color: c.textSecondary,
              ),
            },
            Text(
              EditorTab.of(path).title,
              style: EgeonType.small.copyWith(
                color: active || s.hovered ? c.textPrimary : c.textSecondary,
              ),
            ),
            SizedBox(
              width: EgeonEditorSize.tabClose,
              height: EgeonEditorSize.tabClose,
              child: unsaved && !s.hovered
                  ? Center(
                      child: Container(
                        key: const ValueKey('tab-unsaved'),
                        width: EgeonEditorSize.unsavedDot,
                        height: EgeonEditorSize.unsavedDot,
                        decoration: BoxDecoration(
                          color: c.textSecondary,
                          borderRadius: BorderRadius.circular(EgeonRadius.full),
                        ),
                      ),
                    )
                  : active || s.hovered
                  ? Pressable(
                      onPressed: onClose,
                      semanticLabel: 'Fechar',
                      builder: (context, x) => Container(
                        decoration: BoxDecoration(
                          color: x.hovered
                              ? EgeonColors.overlay8
                              : EgeonColors.clear,
                          borderRadius: BorderRadius.circular(EgeonRadius.xs),
                        ),
                        alignment: Alignment.center,
                        child: EgIcon(
                          EgIcons.x,
                          size: EgeonEditorSize.iconXs,
                          color: c.textSecondary,
                        ),
                      ),
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
