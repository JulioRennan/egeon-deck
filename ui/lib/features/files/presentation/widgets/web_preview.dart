import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/web_preview/web_preview_pane.dart';
import '../../domain/entities/editor_layout.dart';
import '../../domain/entities/picked_quote.dart';
import '../cubit/files_cubit.dart';
import '../cubit/web_preview_cubit.dart';

/// A prévia web de uma aba (decisão 98): a prévia de commons com o que a
/// aba sabe — o endereço vira a aba, o `.html` mostra o caminho e o elemento
/// escolhido vai ao composer, a um agente ou ao arquivo de onde veio.
class WebPreview extends StatelessWidget {
  const WebPreview({required this.tab, super.key});

  /// A aba (o endereço com que ela abriu).
  final String tab;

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
          // A aba passa a ser o endereço novo: reabre nele.
          onNavigate: (target) => files.retab(tab, target),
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
