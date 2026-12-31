import 'wire.dart';

/// Um trecho de texto com estilo. No chat vem do core já partido; na prévia
/// de um `.md` (decisão 98), do [parseMarkdown].
sealed class MdSpan {
  const MdSpan();

  factory MdSpan.fromMap(Map<String, Object?> map) => switch (map['kind']) {
    'bold' => MdBold(map['text']! as String),
    'code' => MdCode(map['text']! as String),
    'link' => MdLink(map['label']! as String, map['url']! as String),
    _ => MdText(map['text'] as String? ?? ''),
  };

  /// O que o olho lê, sem estilo.
  String get plain;
}

class MdText extends MdSpan {
  const MdText(this.text);

  final String text;

  @override
  String get plain => text;
}

class MdBold extends MdSpan {
  const MdBold(this.text);

  final String text;

  @override
  String get plain => text;
}

class MdItalic extends MdSpan {
  const MdItalic(this.text);

  final String text;

  @override
  String get plain => text;
}

class MdCode extends MdSpan {
  const MdCode(this.text);

  final String text;

  @override
  String get plain => text;
}

class MdLink extends MdSpan {
  const MdLink(this.label, this.url);

  final String label;
  final String url;

  @override
  String get plain => label;
}

/// Um bloco de prosa: parágrafo, título, item de lista, código, tabela,
/// citação, alerta ou linha.
sealed class MdBlock {
  const MdBlock();

  factory MdBlock.fromMap(Map<String, Object?> map) {
    List<MdSpan> spans() => mapList(map['spans'], MdSpan.fromMap);
    return switch (map['kind']) {
      'heading' => MdHeading(map['level'] as int? ?? 1, spans()),
      'bullet' => MdBullet(spans()),
      'numbered' => MdNumbered(spans()),
      'code' => MdCodeBlock(
        map['language'] as String?,
        map['text'] as String? ?? '',
      ),
      'table' => MdTable(_cells(map['header']), [
        for (final row in map['rows'] as List? ?? const []) _cells(row),
      ]),
      _ => MdParagraph(spans()),
    };
  }

  /// O texto do bloco como o olho lê, para achar onde caiu uma seleção.
  String get plain => switch (this) {
    MdParagraph(:final spans) ||
    MdHeading(:final spans) ||
    MdBullet(:final spans) ||
    MdNumbered(:final spans) => mdPlain(spans),
    MdCodeBlock(:final text) => text,
    MdTable(:final header, :final rows) => [
      for (final row in [header, ...rows])
        [for (final cell in row) mdPlain(cell)].join('\t'),
    ].join('\n'),
    MdQuote(:final blocks) ||
    MdAlert(:final blocks) => [for (final b in blocks) b.plain].join('\n'),
    MdRule() => '',
  };
}

String mdPlain(List<MdSpan> spans) => [for (final s in spans) s.plain].join();

List<List<MdSpan>> _cells(Object? row) => [
  for (final cell in row as List? ?? const []) mapList(cell, MdSpan.fromMap),
];

class MdParagraph extends MdBlock {
  const MdParagraph(this.spans);

  final List<MdSpan> spans;
}

class MdHeading extends MdBlock {
  const MdHeading(this.level, this.spans);

  final int level;
  final List<MdSpan> spans;
}

/// Item de lista; [depth] é o recuo (0 no primeiro nível).
class MdBullet extends MdBlock {
  const MdBullet(this.spans, {this.depth = 0});

  final List<MdSpan> spans;
  final int depth;
}

/// Item numerado: o número vem no começo dos [spans], como o core o manda.
class MdNumbered extends MdBlock {
  const MdNumbered(this.spans, {this.depth = 0});

  final List<MdSpan> spans;
  final int depth;
}

class MdCodeBlock extends MdBlock {
  const MdCodeBlock(this.language, this.text);

  final String? language;
  final String text;
}

/// Tabela (decisão 90): o cabeçalho e as linhas, cada célula em trechos. Toda
/// linha tem as colunas do cabeçalho.
class MdTable extends MdBlock {
  const MdTable(this.header, this.rows);

  final List<List<MdSpan>> header;
  final List<List<List<MdSpan>>> rows;
}

/// `> texto`: os blocos de dentro.
class MdQuote extends MdBlock {
  const MdQuote(this.blocks);

  final List<MdBlock> blocks;
}

/// Os alertas do GitHub (`> [!NOTE]`); [MdAlertKind.question] é a pergunta
/// aberta da prévia (decisão 98).
enum MdAlertKind { note, tip, important, warning, caution, question }

class MdAlert extends MdBlock {
  const MdAlert(this.kind, this.blocks);

  final MdAlertKind kind;
  final List<MdBlock> blocks;
}

/// `---`.
class MdRule extends MdBlock {
  const MdRule();
}

/// Um trecho a realçar no texto de um bloco, nas posições do [MdBlock.plain].
typedef MdMark = ({int start, int end});

/// Onde um texto selecionado na prévia caiu: do bloco [first] ao [last] (os
/// índices na lista) e o pedaço de cada um.
typedef MdSelection = ({int first, int last, Map<int, MdMark> marks});

/// Acha [selected] (o texto que a seleção copiaria) nos [blocks]: cada linha
/// dela no primeiro bloco, a partir do anterior, que a contém. Nulo quando
/// nenhuma linha casa (a seleção pegou só espaço ou marcador).
MdSelection? locateSelection(List<MdBlock> blocks, String selected) {
  String norm(String s) => s.replaceAll(RegExp(r'[ \t\u00a0]+'), ' ').trim();
  final plains = [for (final b in blocks) norm(b.plain)];
  final marks = <int, MdMark>{};
  var at = 0;
  for (final raw in selected.split('\n')) {
    final line = norm(raw.replaceAll(RegExp(r'^[•☐☑]\s*'), ''));
    if (line.isEmpty) continue;
    for (var i = at; i < plains.length; i++) {
      final start = plains[i].indexOf(line);
      if (start < 0) continue;
      final end = start + line.length;
      final known = marks[i];
      marks[i] = known == null
          ? (start: start, end: end)
          : (
              start: known.start < start ? known.start : start,
              end: known.end > end ? known.end : end,
            );
      at = i;
      break;
    }
  }
  if (marks.isEmpty) return null;
  final keys = marks.keys.toList()..sort();
  return (first: keys.first, last: keys.last, marks: marks);
}

/// Um bloco de um `.md` e as linhas dele no arquivo (1-based, inclusas):
/// é o trecho que um comentário de revisão cita.
typedef MdSourceBlock = ({MdBlock block, int from, int to});

final _heading = RegExp(r'^ {0,3}(#{1,6})(?:\s+(.*?))?\s*#*\s*$');
final _fence = RegExp(r'^ {0,3}(`{3,}|~{3,})\s*([^`\s]*)');
final _rule = RegExp(r'^ {0,3}([-*_])(?:\s*\1){2,}\s*$');
final _bullet = RegExp(r'^(\s*)[-*+]\s+(.*)$');
final _numbered = RegExp(r'^(\s*)(\d{1,9})[.)]\s+(.*)$');
final _quote = RegExp(r'^ {0,3}>\s?(.*)$');
final _alert = RegExp(
  r'^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION|QUESTION)\]\s*(.*)$',
  caseSensitive: false,
);
final _tableRule = RegExp(r'^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)*\|?\s*$');

/// O markdown de um arquivo em blocos, cada um com as suas linhas. Cobre o
/// que uma spec usa: títulos, parágrafos, listas (com recuo), código cercado,
/// tabelas, citações, alertas do GitHub, linhas e o cabeçalho YAML (pulado).
List<MdSourceBlock> parseMarkdown(String text) {
  final lines = text.replaceAll('\r\n', '\n').split('\n');
  return _Blocks(lines).parse();
}

class _Blocks {
  _Blocks(this.lines);

  final List<String> lines;
  final out = <MdSourceBlock>[];
  var at = 0;

  void add(MdBlock block, int from, int to) =>
      out.add((block: block, from: from + 1, to: to + 1));

  List<MdSourceBlock> parse() {
    _frontMatter();
    while (at < lines.length) {
      final line = lines[at];
      if (line.trim().isEmpty) {
        at++;
        continue;
      }
      if (_comment() ||
          _fenced(line) ||
          _headingLine(line) ||
          _ruleLine(line) ||
          _quoted(line) ||
          _table() ||
          _item(line)) {
        continue;
      }
      _paragraph();
    }
    return out;
  }

  void _frontMatter() {
    if (lines.isEmpty || lines.first.trim() != '---') return;
    for (var i = 1; i < lines.length; i++) {
      if (lines[i].trim() == '---' || lines[i].trim() == '...') {
        at = i + 1;
        return;
      }
    }
  }

  bool _comment() {
    if (!lines[at].trimLeft().startsWith('<!--')) return false;
    final start = at;
    while (at < lines.length && !lines[at].contains('-->')) {
      at++;
    }
    at = at < lines.length ? at + 1 : start + 1;
    return true;
  }

  bool _fenced(String line) {
    final m = _fence.firstMatch(line);
    if (m == null) return false;
    final fence = m.group(1)!;
    final language = m.group(2)!;
    final start = at;
    final body = <String>[];
    at++;
    while (at < lines.length) {
      final l = lines[at];
      if (l.trimLeft().startsWith(fence[0] * fence.length) &&
          l.trim().replaceAll(fence[0], '').isEmpty) {
        break;
      }
      body.add(l);
      at++;
    }
    add(
      MdCodeBlock(language.isEmpty ? null : language, body.join('\n')),
      start,
      at < lines.length ? at : lines.length - 1,
    );
    at++;
    return true;
  }

  bool _headingLine(String line) {
    final m = _heading.firstMatch(line);
    if (m == null) return false;
    add(MdHeading(m.group(1)!.length, parseInline(m.group(2) ?? '')), at, at);
    at++;
    return true;
  }

  bool _ruleLine(String line) {
    if (!_rule.hasMatch(line)) return false;
    add(const MdRule(), at, at);
    at++;
    return true;
  }

  bool _quoted(String line) {
    if (!_quote.hasMatch(line)) return false;
    final start = at;
    final inner = <String>[];
    while (at < lines.length) {
      final m = _quote.firstMatch(lines[at]);
      if (m == null) break;
      inner.add(m.group(1)!);
      at++;
    }
    final alert = inner.isEmpty ? null : _alert.firstMatch(inner.first.trim());
    if (alert != null) {
      final kind = MdAlertKind.values.byName(alert.group(1)!.toLowerCase());
      final rest = [
        if (alert.group(2)!.isNotEmpty) alert.group(2)!,
        ...inner.skip(1),
      ];
      add(MdAlert(kind, _inner(rest)), start, at - 1);
    } else {
      add(MdQuote(_inner(inner)), start, at - 1);
    }
    return true;
  }

  List<MdBlock> _inner(List<String> text) => [
    for (final b in _Blocks(text).parse()) b.block,
  ];

  bool _table() {
    if (at + 1 >= lines.length) return false;
    final head = lines[at];
    if (!head.contains('|') || !_tableRule.hasMatch(lines[at + 1])) {
      return false;
    }
    if (!lines[at + 1].contains('-')) return false;
    final header = _row(head);
    final start = at;
    at += 2;
    final rows = <List<List<MdSpan>>>[];
    while (at < lines.length &&
        lines[at].contains('|') &&
        lines[at].trim().isNotEmpty) {
      final cells = _row(lines[at]);
      rows.add([
        for (var i = 0; i < header.length; i++)
          i < cells.length ? cells[i] : const <MdSpan>[],
      ]);
      at++;
    }
    add(MdTable(header, rows), start, at - 1);
    return true;
  }

  List<List<MdSpan>> _row(String line) {
    var t = line.trim();
    if (t.startsWith('|')) t = t.substring(1);
    if (t.endsWith('|') && !t.endsWith(r'\|')) {
      t = t.substring(0, t.length - 1);
    }
    final cells = <String>[];
    final cell = StringBuffer();
    for (var i = 0; i < t.length; i++) {
      if (t[i] == r'\' && i + 1 < t.length && t[i + 1] == '|') {
        cell.write('|');
        i++;
      } else if (t[i] == '|') {
        cells.add(cell.toString());
        cell.clear();
      } else {
        cell.write(t[i]);
      }
    }
    cells.add(cell.toString());
    return [for (final c in cells) parseInline(c.trim())];
  }

  bool _item(String line) {
    final bullet = _bullet.firstMatch(line);
    final numbered = bullet == null ? _numbered.firstMatch(line) : null;
    if (bullet == null && numbered == null) return false;
    final indent = (bullet ?? numbered)!.group(1)!.length;
    final start = at;
    final text = StringBuffer(
      bullet != null ? bullet.group(2)! : numbered!.group(3)!,
    );
    at++;
    while (at < lines.length) {
      final next = lines[at];
      if (next.trim().isEmpty || _startsBlock(next)) break;
      if (_bullet.hasMatch(next) || _numbered.hasMatch(next)) break;
      text.write(' ${next.trim()}');
      at++;
    }
    final depth = indent ~/ 2;
    var body = text.toString();
    // Caixa de tarefa: o ☐/☑ no lugar dos colchetes.
    if (body.startsWith('[ ] ')) body = '☐ ${body.substring(4)}';
    if (body.startsWith('[x] ') || body.startsWith('[X] ')) {
      body = '☑ ${body.substring(4)}';
    }
    final spans = parseInline(body);
    add(
      bullet != null
          ? MdBullet(spans, depth: depth)
          : MdNumbered([
              MdText('${numbered!.group(2)}. '),
              ...spans,
            ], depth: depth),
      start,
      at - 1,
    );
    return true;
  }

  bool _startsBlock(String line) =>
      _heading.hasMatch(line) ||
      _fence.hasMatch(line) ||
      _rule.hasMatch(line) ||
      _quote.hasMatch(line);

  void _paragraph() {
    final start = at;
    final parts = <String>[];
    while (at < lines.length) {
      final line = lines[at];
      if (line.trim().isEmpty) break;
      if (at > start &&
          (_startsBlock(line) ||
              _bullet.hasMatch(line) ||
              _numbered.hasMatch(line))) {
        break;
      }
      // Dois espaços ou a barra no fim quebram a linha.
      final hard = line.endsWith('  ') || line.endsWith(r'\');
      final body = line.trim();
      parts.add(
        hard
            ? '${body.endsWith(r'\') ? body.substring(0, body.length - 1) : body}\n'
            : '$body ',
      );
      at++;
    }
    final joined = parts.join();
    add(MdParagraph(parseInline(joined.trimRight())), start, at - 1);
  }
}

/// Os trechos de uma linha de markdown: `código`, **negrito**, *itálico*,
/// [link](url), <https://…>, ~~riscado~~ (vira texto) e o escape `\`.
List<MdSpan> parseInline(String text) {
  final out = <MdSpan>[];
  final plain = StringBuffer();
  void flush() {
    if (plain.isEmpty) return;
    out.add(MdText(plain.toString()));
    plain.clear();
  }

  var i = 0;
  while (i < text.length) {
    final ch = text[i];
    if (ch == r'\' && i + 1 < text.length && _escapable(text[i + 1])) {
      plain.write(text[i + 1]);
      i += 2;
      continue;
    }
    if (ch == '`') {
      var ticks = 0;
      while (i + ticks < text.length && text[i + ticks] == '`') {
        ticks++;
      }
      final fence = '`' * ticks;
      final close = text.indexOf(fence, i + ticks);
      if (close > 0) {
        flush();
        out.add(MdCode(text.substring(i + ticks, close).trim()));
        i = close + ticks;
        continue;
      }
      plain.write(fence);
      i += ticks;
      continue;
    }
    if (text.startsWith('**', i) || text.startsWith('__', i)) {
      final mark = text.substring(i, i + 2);
      final close = text.indexOf(mark, i + 2);
      if (close > i + 2) {
        flush();
        out.addAll(_styled(text.substring(i + 2, close), MdBold.new));
        i = close + 2;
        continue;
      }
    }
    if (text.startsWith('~~', i)) {
      final close = text.indexOf('~~', i + 2);
      if (close > i + 2) {
        plain.write(mdPlain(parseInline(text.substring(i + 2, close))));
        i = close + 2;
        continue;
      }
    }
    if ((ch == '*' || ch == '_') &&
        i + 1 < text.length &&
        text[i + 1] != ' ' &&
        (ch == '*' || i == 0 || !_word(text[i - 1]))) {
      final close = _closing(text, ch, i + 1);
      if (close > i + 1) {
        flush();
        out.addAll(_styled(text.substring(i + 1, close), MdItalic.new));
        i = close + 1;
        continue;
      }
    }
    if (ch == '!' && text.startsWith('[', i + 1)) {
      final link = _link(text, i + 1);
      if (link != null) {
        plain.write(link.label);
        i = link.end;
        continue;
      }
    }
    if (ch == '[') {
      final link = _link(text, i);
      if (link != null) {
        flush();
        out.add(MdLink(link.label, link.url));
        i = link.end;
        continue;
      }
    }
    if (ch == '<') {
      final close = text.indexOf('>', i);
      final inside = close > 0 ? text.substring(i + 1, close) : '';
      if (inside.startsWith('http://') || inside.startsWith('https://')) {
        flush();
        out.add(MdLink(inside, inside));
        i = close + 1;
        continue;
      }
    }
    plain.write(ch);
    i++;
  }
  flush();
  return out;
}

/// O miolo do negrito ou do itálico: o resto vira texto com [style], mas o link
/// continua link. Achatado junto, `**[rótulo](url)**` perdia o clique.
List<MdSpan> _styled(String inner, MdSpan Function(String text) style) {
  final out = <MdSpan>[];
  final plain = StringBuffer();
  void flush() {
    if (plain.isEmpty) return;
    out.add(style(plain.toString()));
    plain.clear();
  }

  for (final span in parseInline(inner)) {
    if (span is MdLink) {
      flush();
      out.add(span);
    } else {
      plain.write(span.plain);
    }
  }
  flush();
  return out;
}

bool _escapable(String ch) => r'\`*_{}[]()#+-.!|~<>'.contains(ch);

bool _word(String ch) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(ch);

int _closing(String text, String mark, int from) {
  for (var j = from; j < text.length; j++) {
    if (text[j] != mark || text[j - 1] == ' ') continue;
    if (text.startsWith(mark * 2, j)) {
      j++;
      continue;
    }
    if (mark == '_' && j + 1 < text.length && _word(text[j + 1])) continue;
    return j;
  }
  return -1;
}

({String label, String url, int end})? _link(String text, int open) {
  var depth = 0;
  var close = -1;
  for (var j = open; j < text.length; j++) {
    if (text[j] == '[') depth++;
    if (text[j] == ']') {
      depth--;
      if (depth == 0) {
        close = j;
        break;
      }
    }
  }
  if (close < 0 || !text.startsWith('(', close + 1)) return null;
  final end = text.indexOf(')', close + 2);
  if (end < 0) return null;
  final target = text.substring(close + 2, end).trim();
  final url = target.split(RegExp(r'\s+')).first;
  return (
    label: mdPlain(parseInline(text.substring(open + 1, close))),
    url: url.startsWith('<') && url.endsWith('>')
        ? url.substring(1, url.length - 1)
        : url,
    end: end + 1,
  );
}
