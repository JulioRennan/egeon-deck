import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/section.dart';
import '../../../../commons/widgets/stage.dart';
import '../../../../core/adapters/injector.dart';
import '../cubit/document_cubit.dart';
import '../cubit/page_cubit.dart';
import '../cubit/preview_cubit.dart';
import '../cubit/review_cubit.dart';
import 'document_view.dart';
import 'page_view.dart';
import 'preview_tabs.dart';

/// O que os agentes abriram na prévia do computador, para acompanhar daqui: os
/// documentos (decisões 152 e 163) e as páginas (decisão 153).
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
              tabs: tabs,
              shown: shown,
              onPick: (item) => item.tab == shown.tab && item.path == null
                  ? onAddress(item)
                  : context.read<PreviewCubit>().look(item),
              onClose: onClose,
            ),
          Expanded(child: _shown(context, shown)),
        ],
      ),
    },
  );

  Widget _shown(BuildContext context, PreviewItem item) => switch (item.path) {
    null => BlocProvider.value(
      key: ValueKey(item.tab),
      value: pageOf(item),
      child: WebPageView(
        opener: item.opener,
        onCite: onCite,
        full: full,
        onFull: onFull,
      ),
    ),
    final path => MultiBlocProvider(
      key: ValueKey(item.tab),
      providers: [
        BlocProvider(
          create: (_) => inject<DocumentCubit>((
            bench: benchId,
            path: path,
            prose: item.prose,
          )),
        ),
        BlocProvider.value(value: reviewOf(path)),
      ],
      child: DocumentView(
        opener: item.opener,
        reader: readerOf(item.tab),
        full: full,
        onFull: onFull,
        onCite: onCite,
        onTalk: onTalk,
      ),
    ),
  };
}

/// Um recado no meio da tela, que rola quando ela é baixa.
class _Scrolled extends StatelessWidget {
  const _Scrolled(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Center(child: SingleChildScrollView(child: child));
}
