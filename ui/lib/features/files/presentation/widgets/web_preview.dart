import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/web_preview/web_preview_pane.dart';
import '../../../../commons/widgets/web_preview/web_unavailable.dart';
import '../../../../commons/widgets/web_surface.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../domain/entities/editor_layout.dart';
import '../../domain/entities/picked_quote.dart';
import '../cubit/files_cubit.dart';
import '../cubit/served_file_cubit.dart';
import '../cubit/web_preview_cubit.dart';

/// A prévia web de uma aba (decisão 98): a prévia de commons com o que a
/// aba sabe — o endereço vira a aba, o `.html` mostra o caminho e o elemento
/// escolhido vai ao composer, a um agente ou ao arquivo de onde veio.
class WebPreview extends StatelessWidget {
  const WebPreview({required this.tab, required this.onNavigate, super.key});

  /// A aba (o endereço com que ela abriu).
  final String tab;

  /// O endereço novo digitado na barra: a aba passa a ser ele, onde ela
  /// estiver (o grupo do editor ou a janela de prévia).
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WebPreviewCubit>();
    final files = context.read<FilesCubit>();
    final file = cubit.file;
    return BlocBuilder<WebPreviewCubit, WebPreviewState>(
      buildWhen: (a, b) => a.agent != b.agent,
      builder: (context, state) {
        final agent = state.agent;
        return WebPreviewPane(
          controller: cubit.preview,
          address: file,
          file: file != null,
          autofocus: tab == EditorTab.blankWeb,
          addressHint: switch ((file, agent)) {
            (_?, _) => 'recarrega quando a bancada muda',
            (null, null) => 'recarrega quando um agente salva',
            (null, final agent?) => 'recarrega quando $agent salva',
          },
          onNavigate: onNavigate,
          pickActions: (element) => [
            WebPickAction(
              key: const ValueKey('web-cite'),
              label: 'Citar no composer',
              onPressed: () => files.cite(element.quote),
            ),
            if (agent != null)
              WebPickAction(
                key: const ValueKey('web-send'),
                label: 'Mandar para $agent',
                kind: ButtonKind.ghost,
                onPressed: () => files.sendTo(agent, element.quote),
              ),
            if (element.file case final path?)
              WebPickAction(
                key: const ValueKey('web-open-file'),
                label: 'Abrir ${path.split('/').last}',
                kind: ButtonKind.ghost,
                onPressed: () {
                  files.open(path, beside: true);
                  if (element.line case final line?) files.reveal(path, line);
                },
              ),
          ],
        );
      },
    );
  }
}

/// A prévia web da aba [tab]: o endereço [url] ou o `.html` [file] da
/// bancada, servido pelo core (decisão 99). Sem página nativa (Windows,
/// Linux), o aviso que leva ao navegador: o endereço, ou a `url` do servidor.
/// Na janela de prévia ([inWindow], decisão 101) o endereço novo troca a aba
/// dela, não a do editor.
class WebTabView extends StatelessWidget {
  const WebTabView({
    required this.tab,
    required this.url,
    this.file,
    this.inWindow = false,
    super.key,
  });

  final String tab;
  final String url;
  final String? file;
  final bool inWindow;

  @override
  Widget build(BuildContext context) {
    final files = context.read<FilesCubit>();
    final file = this.file;
    if (!hasWebSurface) {
      if (file == null) {
        return WebUnavailable(
          label: EditorTab.webTitle(url),
          url: url,
          onOpenExternal: (url) => unawaited(files.openInBrowser(url)),
        );
      }
      return BlocProvider(
        create: (_) => inject<ServedFileCubit>((
          workbenchId: files.workbenchId,
          path: file,
        )),
        child: BlocBuilder<ServedFileCubit, ServedFileState>(
          builder: (context, served) => switch (served) {
            ServedWaiting() => WebUnavailable(label: file),
            ServedReady(:final url) => WebUnavailable(
              label: file,
              url: url,
              onOpenExternal: (url) => unawaited(files.openInBrowser(url)),
            ),
            ServedFailed(:final message) => WebUnavailable(
              label: file,
              failure: message,
            ),
          },
        ),
      );
    }
    // As cores lidas aqui, no build: o create não escuta o tema.
    final script = webPreviewScript(context.eg);
    return BlocProvider(
      create: (_) => inject<WebPreviewCubit>((
        workbenchId: files.workbenchId,
        url: url,
        script: script,
        opener: files.openerOf(url),
        file: file,
      )),
      child: WebPreview(
        tab: tab,
        onNavigate: (target) => inWindow
            ? files.retabPreview(tab, target)
            : files.retab(tab, target),
      ),
    );
  }
}
