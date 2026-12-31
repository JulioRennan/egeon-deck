import 'dart:async';
import 'dart:math' as math;

import 'package:egeon_ds/commons/widgets/eg/code_block.dart' show highlightLine;
import 'package:egeon_ds/commons/widgets/eg/eg_icon.dart';
import 'package:egeon_ds/commons/widgets/eg/spinner.dart';
import 'package:egeon_ds/commons/widgets/markdown_reader/markdown_reader.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_preview.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/screen.dart';
import '../../../../commons/widgets/section.dart';
import '../cubit/document_cubit.dart';
import '../cubit/review_cubit.dart';
import 'byline.dart';
import 'page_view.dart' show Cite;
import 'prose_view.dart';
import 'sections_sheet.dart';

/// O arquivo da aba, com quem mexe nele em cima; em tela cheia, só o arquivo.
class DocumentView extends StatelessWidget {
  const DocumentView({
    required this.opener,
    required this.reader,
    required this.full,
    required this.onFull,
    required this.onCite,
    required this.onTalk,
    super.key,
  });

  final String? opener;

  /// Onde a leitura está, que sobrevive a esta tela.
  final MarkdownReaderController reader;
  final bool full;
  final VoidCallback onFull;
  final Cite onCite;

  /// Abre a conversa com um agente.
  final ValueChanged<String> onTalk;

  @override
  Widget build(BuildContext context) =>
      BlocConsumer<DocumentCubit, DocumentState>(
        listener: (context, state) {
          final review = context.read<ReviewCubit>()
            ..author(state.file?.last?.node);
          if (state case DocumentProse(:final document)) {
            review.carry(document.text.split('\n'));
          }
        },
        builder: (context, state) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Com o teclado aberto, o lugar é do texto.
            if (!full && MediaQuery.viewInsetsOf(context).bottom == 0)
              Byline(
                opener: opener,
                writer: state.file?.lockedBy,
                last: state.file?.last,
                actions: [
                  if (state case DocumentProse(:final document)
                      when document.sections.isNotEmpty)
                    TouchIcon(
                      EgIcons.menu,
                      key: const ValueKey('sections'),
                      label: 'Neste documento',
                      size: 18,
                      onPressed: () => unawaited(
                        showSections(
                          context,
                          document: document,
                          reader: reader,
                        ),
                      ),
                    ),
                  if (state is! DocumentGone && state is! DocumentUnreadable)
                    TouchIcon(
                      EgIcons.maximize,
                      key: const ValueKey('full'),
                      label: 'Tela cheia',
                      size: 18,
                      onPressed: onFull,
                    ),
                ],
              ),
            Expanded(
              child: ColoredBox(
                color: context.eg.graphite,
                child: _body(context, state),
              ),
            ),
          ],
        ),
      );

  Widget _body(BuildContext context, DocumentState state) {
    // A borda segura de baixo e, em tela cheia, o botão de sair, que flutua:
    // o fim do texto rola até acima deles.
    final foot = MediaQuery.viewPaddingOf(context).bottom + (full ? 60 : 14);
    final padding = EgeonPreviewSize.touchPadding.copyWith(
      bottom: math.max(EgeonPreviewSize.touchPadding.bottom, foot),
    );
    return switch (state) {
      DocumentOpening() => const Center(child: Spinner(size: 24)),
      DocumentGone() => const Center(
        child: EmptyNote(title: 'O arquivo foi apagado'),
      ),
      DocumentUnreadable() => const Center(
        child: EmptyNote(title: 'O arquivo não tem texto para mostrar'),
      ),
      DocumentProse(:final document) => ProseView(
        document: document,
        reader: reader,
        padding: padding,
        // Em pé e em tela cheia, o botão de sair fica ao lado da barra.
        barInset: EdgeInsets.only(
          right: full && MediaQuery.sizeOf(context).height >= 500 ? 72 : 12,
          bottom: MediaQuery.viewPaddingOf(context).bottom + 4,
        ),
        onCite: onCite,
        onTalk: onTalk,
      ),
      DocumentCode(:final lines) => _Code(lines, padding: padding),
    };
  }
}

/// Um arquivo de código: as linhas inteiras, e a tela rola para o lado.
class _Code extends StatelessWidget {
  const _Code(this.lines, {required this.padding});

  final List<String> lines;
  final EdgeInsets padding;

  /// O tab não tem largura no Flutter.
  static String _shown(String line) => line.replaceAll('\t', '    ');

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = TouchType.code.copyWith(color: c.synText);
    final longest = lines
        .map(_shown)
        .fold(
          '',
          (longest, line) => line.length > longest.length ? line : longest,
        );
    final ruler = TextPainter(
      text: TextSpan(text: longest, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final wide = ruler.width.ceilToDouble() + padding.horizontal;
    ruler.dispose();
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: math.max(box.maxWidth, wide),
          child: ListView.builder(
            padding: padding,
            itemCount: lines.length,
            itemBuilder: (context, i) => Text.rich(
              TextSpan(children: highlightLine(_shown(lines[i]), c)),
              maxLines: 1,
              softWrap: false,
              style: style,
            ),
          ),
        ),
      ),
    );
  }
}
