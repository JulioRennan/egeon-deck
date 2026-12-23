import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/web_preview/web_preview_pane.dart';
import '../../domain/entities/picked_quote.dart';
import '../../domain/entities/preview_source.dart';
import '../../../../core/adapters/injector.dart';
import '../cubit/chrome_logins_cubit.dart';
import '../cubit/web_preview_cubit.dart';
import 'chrome_logins_button.dart';

/// A prévia web (decisão 98): a página de commons com o que a prévia sabe —
/// o endereço novo vai a quem a abriu, o `.html` mostra o caminho e o
/// elemento escolhido vai ao composer, a um agente ou, no editor, ao arquivo
/// de onde veio.
class WebPreview extends StatelessWidget {
  const WebPreview({
    required this.tab,
    required this.onNavigate,
    this.onOpenFile,
    super.key,
  });

  /// A aba (o endereço com que ela abriu).
  final String tab;

  /// O endereço novo digitado na barra.
  final ValueChanged<String>? onNavigate;

  /// "Abrir `<arquivo>`" do elemento escolhido, na linha dele; sem isso (a
  /// prévia do agente), a ação não aparece.
  final void Function(String path, int? line)? onOpenFile;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WebPreviewCubit>();
    final file = cubit.file;
    final onOpenFile = this.onOpenFile;
    return BlocBuilder<WebPreviewCubit, WebPreviewState>(
      buildWhen: (a, b) => a.agent != b.agent || a.profileId != b.profileId,
      builder: (context, state) {
        final agent = state.agent;
        return WebPreviewPane(
          controller: cubit.preview,
          address: file,
          file: file != null,
          autofocus: tab == PreviewSource.blankWeb,
          addressHint: switch ((file, agent)) {
            (_?, _) => 'recarrega quando a bancada muda',
            (null, null) => 'recarrega quando um agente salva',
            (null, final agent?) => 'recarrega quando $agent salva',
          },
          onNavigate: onNavigate,
          trailing: switch (state.profileId) {
            final profileId? => BlocProvider(
              key: ValueKey(profileId),
              create: (_) => inject<ChromeLoginsCubit>(profileId),
              child: ChromeLoginsButton(
                onImported: () => unawaited(cubit.reload()),
              ),
            ),
            null => null,
          },
          pickActions: (element) => [
            WebPickAction(
              key: const ValueKey('web-cite'),
              label: 'Citar no composer',
              onPressed: () => cubit.cite(element.quote),
            ),
            if (agent != null)
              WebPickAction(
                key: const ValueKey('web-send'),
                label: 'Mandar para $agent',
                kind: ButtonKind.ghost,
                onPressed: () => cubit.sendTo(agent, element.quote),
              ),
            if ((element.file, onOpenFile) case (final path?, final open?))
              WebPickAction(
                key: const ValueKey('web-open-file'),
                label: 'Abrir ${path.split('/').last}',
                kind: ButtonKind.ghost,
                onPressed: () => open(path, element.line),
              ),
          ],
        );
      },
    );
  }
}
