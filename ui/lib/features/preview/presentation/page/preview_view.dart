import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/web_preview/web_page.dart';
import '../../../../commons/widgets/web_preview/web_unavailable.dart';
import '../../../../commons/widgets/web_surface.dart';
import '../../../../core/adapters/injector.dart';
import '../../../../theme/egeon_colors.dart';
import '../../domain/entities/preview_source.dart';
import '../cubit/markdown_preview_cubit.dart';
import '../cubit/preview_review_cubit.dart';
import '../cubit/served_file_cubit.dart';
import '../cubit/web_preview_cubit.dart';
import '../widgets/markdown_preview.dart';
import '../widgets/web_preview.dart';

/// A prévia: um componente só, o mesmo na janela do agente e numa aba do
/// editor (decisões 98 e 101). [tab] diz o que mostrar — `preview:<caminho>`
/// (o markdown com comentários e revisão, ou o `.html` servido pela bancada)
/// ou um endereço. Quem a põe na tela só diz quem a abriu e o que fazer com
/// os pedidos dela; ela não sabe do editor.
class PreviewView extends StatelessWidget {
  const PreviewView({
    required this.workbenchId,
    required this.tab,
    this.opener,
    this.onNavigate,
    this.onMissing,
    this.onOpenFile,
    this.onTalkTo,
    super.key,
  });

  final String workbenchId;
  final String tab;

  /// O agente que abriu a prévia: o markdown segue a escrita dele e a página
  /// recarrega quando ele salva.
  final String? opener;

  /// O endereço novo digitado na barra da prévia web.
  final ValueChanged<String>? onNavigate;

  /// O arquivo sumiu: "Fechar a aba".
  final VoidCallback? onMissing;

  /// "Abrir `<arquivo>`" do elemento escolhido na página.
  final void Function(String path, int? line)? onOpenFile;

  /// Abre a conversa com o agente de um pedido.
  final ValueChanged<String>? onTalkTo;

  @override
  Widget build(BuildContext context) => switch (PreviewSource.of(tab)) {
    PreviewMarkdown(:final path) => MultiBlocProvider(
      key: ValueKey('preview-md-$path'),
      providers: [
        BlocProvider(
          create: (_) => inject<MarkdownPreviewCubit>((
            workbenchId: workbenchId,
            path: path,
          )),
        ),
        BlocProvider(
          create: (_) => inject<PreviewReviewCubit>((
            workbenchId: workbenchId,
            path: path,
            private: false,
          )),
        ),
      ],
      child: MarkdownPreview(
        path: path,
        follow: opener != null,
        onMissing: onMissing,
        onTalkTo: onTalkTo,
      ),
    ),
    PreviewHtml(:final path) => _web(context, url: tab, file: path),
    PreviewUrl(:final url) => _web(context, url: url),
  };

  /// A página nativa ou, sem ela (Windows, Linux), o aviso que leva ao
  /// navegador: o endereço, ou a `url` do servidor (decisão 99).
  Widget _web(BuildContext context, {required String url, String? file}) {
    if (!hasWebSurface) {
      final label = file ?? PreviewSource.webTitle(url);
      return BlocProvider(
        key: ValueKey('preview-link-$url'),
        create: (_) => inject<ServedFileCubit>((
          workbenchId: workbenchId,
          path: file ?? url,
          url: file == null ? url : null,
        )),
        child: BlocBuilder<ServedFileCubit, ServedFileState>(
          builder: (context, served) => switch (served) {
            ServedWaiting() => WebUnavailable(label: label),
            ServedReady(:final url) => WebUnavailable(
              label: label,
              url: url,
              onOpenExternal: (url) =>
                  unawaited(context.read<ServedFileCubit>().openInBrowser(url)),
            ),
            ServedFailed(:final message) => WebUnavailable(
              label: label,
              failure: message,
            ),
          },
        ),
      );
    }
    // As cores lidas aqui, no build: o create não escuta o tema.
    final script = webPreviewScript(context.eg);
    return BlocProvider(
      key: ValueKey('preview-web-$url'),
      create: (_) => inject<WebPreviewCubit>((
        workbenchId: workbenchId,
        url: url,
        script: script,
        opener: opener,
        file: file,
      )),
      child: WebPreview(
        tab: url,
        onNavigate: onNavigate,
        onOpenFile: onOpenFile,
      ),
    );
  }
}
