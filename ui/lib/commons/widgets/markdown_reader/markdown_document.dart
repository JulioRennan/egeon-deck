import '../../utils/markdown.dart';

/// Um título do documento: o índice do bloco dele, o texto e o nível;
/// [question] marca a seção com pergunta aberta.
typedef MarkdownSection = ({int block, String title, int level, bool question});

/// Um markdown pronto para o [MarkdownReader]: os blocos com as linhas de
/// onde vieram e os títulos. Quem tem só o texto monta com [parse], uma vez
/// por texto.
class MarkdownDocument {
  MarkdownDocument({
    required this.text,
    required this.blocks,
    required this.sections,
  });

  factory MarkdownDocument.parse(String text) {
    final blocks = parseMarkdown(text);
    return MarkdownDocument(
      text: text,
      blocks: blocks,
      sections: markdownSections(blocks),
    );
  }

  final String text;
  final List<MdSourceBlock> blocks;
  final List<MarkdownSection> sections;

  late final List<String> _lines = text.replaceAll('\r\n', '\n').split('\n');

  /// As linhas do bloco [index], como estão no arquivo.
  String sourceOf(int index) {
    final b = blocks[index];
    return _lines
        .sublist(
          (b.from - 1).clamp(0, _lines.length),
          b.to.clamp(0, _lines.length),
        )
        .join('\n');
  }

  /// O primeiro bloco deste documento que não está igual em [before] (pelas
  /// linhas dele), ou nulo se nada mudou. Bloco que sumiu do fim conta como
  /// mudança no último.
  int? firstChangeFrom(MarkdownDocument before) {
    final common = blocks.length < before.blocks.length
        ? blocks.length
        : before.blocks.length;
    for (var i = 0; i < common; i++) {
      if (sourceOf(i) != before.sourceOf(i)) return i;
    }
    if (blocks.length > common) return common;
    if (before.blocks.length > common && blocks.isNotEmpty) {
      return blocks.length - 1;
    }
    return null;
  }

  /// A seção do bloco [index]: o título mais próximo antes dele (ou o
  /// próprio), ou nulo antes do primeiro título.
  MarkdownSection? sectionOf(int index) {
    MarkdownSection? found;
    for (final s in sections) {
      if (s.block > index) break;
      found = s;
    }
    return found;
  }
}

/// Os títulos do documento, em ordem: o índice "Neste documento" e a seção
/// de cada comentário.
List<MarkdownSection> markdownSections(List<MdSourceBlock> blocks) {
  final out = <MarkdownSection>[];
  for (final (i, b) in blocks.indexed) {
    final block = b.block;
    if (block is MdHeading) {
      out.add((
        block: i,
        title: mdPlain(block.spans).trim(),
        level: block.level,
        question: false,
      ));
    } else if (block is MdAlert &&
        block.kind == MdAlertKind.question &&
        out.isNotEmpty &&
        !out.last.question) {
      final last = out.removeLast();
      out.add((
        block: last.block,
        title: last.title,
        level: last.level,
        question: true,
      ));
    }
  }
  return out;
}
