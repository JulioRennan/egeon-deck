import 'dart:math' as math;

import 'package:egeon_client/commons/utils/markdown.dart';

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

  /// O lugar de cada bloco deste documento em [before], pelas linhas, ou
  /// nulo no bloco novo ou mudado. Entre o começo e o fim iguais, a maior
  /// sequência em comum; trecho grande demais para comparar conta como
  /// mudado inteiro.
  List<int?> matchFrom(MarkdownDocument before) {
    final mine = _sources;
    final theirs = before._sources;
    final n = mine.length;
    final m = theirs.length;
    final out = List<int?>.filled(n, null);
    var head = 0;
    while (head < n && head < m && mine[head] == theirs[head]) {
      out[head] = head;
      head++;
    }
    var tail = 0;
    while (tail < n - head &&
        tail < m - head &&
        mine[n - 1 - tail] == theirs[m - 1 - tail]) {
      out[n - 1 - tail] = m - 1 - tail;
      tail++;
    }
    final a = n - head - tail;
    final b = m - head - tail;
    if (a == 0 || b == 0 || a * b > _matchLimit) return out;
    final common = [for (var i = 0; i <= a; i++) List<int>.filled(b + 1, 0)];
    for (var i = a - 1; i >= 0; i--) {
      for (var j = b - 1; j >= 0; j--) {
        common[i][j] = mine[head + i] == theirs[head + j]
            ? common[i + 1][j + 1] + 1
            : math.max(common[i + 1][j], common[i][j + 1]);
      }
    }
    for (var i = 0, j = 0; i < a && j < b;) {
      if (mine[head + i] == theirs[head + j]) {
        out[head + i] = head + j;
        i++;
        j++;
      } else if (common[i + 1][j] >= common[i][j + 1]) {
        i++;
      } else {
        j++;
      }
    }
    return out;
  }

  /// Quantas comparações o [matchFrom] aceita fazer no trecho do meio.
  static const _matchLimit = 250000;

  late final List<String> _sources = [
    for (var i = 0; i < blocks.length; i++) sourceOf(i),
  ];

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
