import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../cubit/document_cubit.dart';
import '../cubit/page_cubit.dart';
import '../cubit/preview_cubit.dart';
import '../cubit/review_cubit.dart';
import 'document_view.dart';
import 'page_view.dart';

/// O que uma aba mostra: a página ou o documento.
class PreviewPane extends StatelessWidget {
  const PreviewPane({
    required this.benchId,
    required this.item,
    required this.reader,
    required this.reviewOf,
    required this.page,
    required this.onCite,
    required this.onTalk,
    required this.full,
    required this.onFull,
    this.owner,
    super.key,
  });

  final String benchId;
  final PreviewItem item;

  /// Onde a leitura está, que sobrevive a esta tela, como a [page].
  final MarkdownReaderController Function() reader;
  final ReviewCubit Function(String path) reviewOf;
  final PageCubit Function() page;
  final Cite onCite;
  final ValueChanged<String> onTalk;
  final bool full;
  final VoidCallback onFull;

  /// De quem é a página, quando não é de um agente da bancada.
  final PageOwner? owner;

  @override
  Widget build(BuildContext context) => switch (item.path) {
    null => BlocProvider.value(
      value: page(),
      child: WebPageView(
        opener: item.opener,
        owner: owner,
        onCite: onCite,
        full: full,
        onFull: onFull,
      ),
    ),
    final path => MultiBlocProvider(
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
        reader: reader(),
        full: full,
        onFull: onFull,
        onCite: onCite,
        onTalk: onTalk,
      ),
    ),
  };
}
