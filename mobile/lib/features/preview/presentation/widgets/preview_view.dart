import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../chat/presentation/widgets/people.dart';
import '../cubit/page_cubit.dart';
import '../cubit/preview_cubit.dart';
import '../cubit/review_cubit.dart';
import 'page_view.dart';
import 'preview_pane.dart';
import 'preview_tabs.dart';

/// O que os agentes abriram na prévia do computador, para acompanhar daqui: os
/// documentos (decisões 152 e 163) e as páginas (decisão 165).
class PreviewView extends StatelessWidget {
  const PreviewView({
    required this.benchId,
    required this.readerOf,
    required this.reviewOf,
    required this.pageOf,
    required this.onAddress,
    required this.onCite,
    required this.onTalk,
    required this.onClose,
    required this.full,
    required this.onFull,
    super.key,
  });

  final String benchId;

  /// Onde a leitura de cada aba está: ir à conversa e voltar continua dali.
  final MarkdownReaderController Function(String tab) readerOf;

  /// Os comentários de um arquivo, com o que se escreve agora.
  final ReviewCubit Function(String path) reviewOf;

  /// A página de uma aba, que também continua aberta.
  final PageCubit Function(PreviewItem item) pageOf;

  /// Tocou de novo na aba da página à vista.
  final ValueChanged<PreviewItem> onAddress;
  final Cite onCite;

  /// Abre a conversa com um agente.
  final ValueChanged<String> onTalk;

  /// O × de uma aba.
  final ValueChanged<PreviewItem> onClose;

  /// Só o documento na tela.
  final bool full;
  final VoidCallback onFull;

  @override
  Widget build(BuildContext context) => BlocBuilder<PreviewCubit, PreviewState>(
    builder: (context, state) => switch (state) {
      PreviewWaiting() => const Center(child: Spinner(size: 24)),
      PreviewEmpty() => const _Scrolled(
        EmptyNote(
          title: 'Nenhuma prévia aberta',
          text:
              'Quando um agente abrir um documento ou uma página no '
              'computador, aparece aqui.',
          child: FittedBox(fit: BoxFit.scaleDown, child: Cast()),
        ),
      ),
      PreviewOpen(:final tabs, :final shown) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!full)
            PreviewTabs(
              tabs: [
                for (final item in tabs)
                  (
                    id: item.tab,
                    title: item.title,
                    web: item.path == null,
                    color: switch (item.opener) {
                      null => null,
                      final opener => People.colorOf(context, opener),
                    },
                  ),
              ],
              shown: shown.tab,
              onPick: (tab) => tab == shown.tab && shown.path == null
                  ? onAddress(shown)
                  : context.read<PreviewCubit>().look(_item(tabs, tab)),
              onClose: (tab) => onClose(_item(tabs, tab)),
            ),
          Expanded(
            child: PreviewPane(
              key: ValueKey(shown.tab),
              benchId: benchId,
              item: shown,
              reader: () => readerOf(shown.tab),
              reviewOf: reviewOf,
              page: () => pageOf(shown),
              onCite: onCite,
              onTalk: onTalk,
              full: full,
              onFull: onFull,
            ),
          ),
        ],
      ),
    },
  );
}

PreviewItem _item(List<PreviewItem> tabs, String tab) =>
    tabs.firstWhere((item) => item.tab == tab);

/// Um recado no meio da tela, que rola quando ela é baixa.
class _Scrolled extends StatelessWidget {
  const _Scrolled(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Center(child: SingleChildScrollView(child: child));
}
