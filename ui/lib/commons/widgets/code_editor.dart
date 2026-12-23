import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:re_editor/re_editor.dart' as re;
import 'package:re_highlight/languages/bash.dart';
import 'package:re_highlight/languages/c.dart';
import 'package:re_highlight/languages/cpp.dart';
import 'package:re_highlight/languages/css.dart';
import 'package:re_highlight/languages/dart.dart';
import 'package:re_highlight/languages/go.dart';
import 'package:re_highlight/languages/ini.dart';
import 'package:re_highlight/languages/java.dart';
import 'package:re_highlight/languages/javascript.dart';
import 'package:re_highlight/languages/json.dart';
import 'package:re_highlight/languages/kotlin.dart';
import 'package:re_highlight/languages/markdown.dart';
import 'package:re_highlight/languages/python.dart';
import 'package:re_highlight/languages/rust.dart';
import 'package:re_highlight/languages/sql.dart';
import 'package:re_highlight/languages/swift.dart';
import 'package:re_highlight/languages/typescript.dart';
import 'package:re_highlight/languages/xml.dart';
import 'package:re_highlight/languages/yaml.dart';
import 'package:re_highlight/re_highlight.dart' show Mode;

import '../../theme/egeon_colors.dart';
import '../../theme/egeon_editor.dart';
import '../../theme/egeon_type.dart';
import '../utils/code_highlights.dart';
import '../utils/text_edit.dart';

/// Um trecho de linhas selecionado, 1-based, `to` incluso.
typedef LineRange = ({int from, int to});

/// O texto de um [CodeEditorView]: embrulha o controlador do `re_editor`
/// para nenhuma feature importar a biblioteca.
class CodeEditorController extends ChangeNotifier {
  CodeEditorController(String text)
    : lineBreak = text.contains('\r\n') ? '\r\n' : '\n' {
    _inner = re.CodeLineEditingController(
      codeLines: re.CodeLines.fromText(text),
      options: re.CodeLineOptions(
        lineBreak: lineBreak == '\r\n'
            ? re.TextLineBreak.crlf
            : re.TextLineBreak.lf,
      ),
      spanBuilder: _paint,
    );
    _lines = _inner.codeLines;
    _lineTexts = _textsOf(_lines);
    _inner.addListener(_changed);
  }

  late final re.CodeLineEditingController _inner;
  late re.CodeLines _lines;
  late List<String> _lineTexts;
  final _edits = <TextEdit>[];
  int _textRevision = 0;

  /// A quebra de linha do texto: a que ele tinha ao abrir.
  final String lineBreak;
  CodeHighlights? _highlights;

  /// O que chegou pelo [highlights], antes de levado ao texto atual.
  CodeHighlights? _given;
  var _repaintQueued = false;
  var _disposed = false;

  /// Muda só quando o texto muda (não a cada movimento do cursor): quem
  /// guarda o buffer compara isto antes de ler o [text] inteiro.
  int get textRevision => _textRevision;

  void _changed() {
    if (!identical(_inner.codeLines, _lines)) {
      _lines = _inner.codeLines;
      _textRevision++;
      final next = _textsOf(_lines);
      if (lineEdit(_lineTexts, next, lineBreak) case final edit?) {
        _edits.add(edit);
      }
      _lineTexts = next;
      // Na mesma tecla, senão a linha pisca: os trechos andam com o texto e
      // só o que é novo de verdade espera a resposta do core.
      _highlights = _highlights?.carriedTo(next);
    }
    notifyListeners();
  }

  static List<String> _textsOf(re.CodeLines lines) => [
    for (final line in lines.toList()) line.text,
  ];

  /// As linhas do texto, sem as quebras.
  List<String> get lines => _lineTexts;

  /// As trocas desde a última chamada, em ordem, cada uma sobre o texto que a
  /// anterior deixou.
  List<TextEdit> takeEdits() {
    final taken = [..._edits];
    _edits.clear();
    return taken;
  }

  /// As cores do core Rust (decisão 96), para este texto ou para um anterior
  /// a ele; nulo volta ao realce local.
  CodeHighlights? get highlights => _highlights;

  set highlights(CodeHighlights? value) {
    if (identical(value, _given)) return;
    _given = value;
    _highlights = value?.carriedTo(_lineTexts);
    // O re_editor guarda os parágrafos já montados: refaz os visíveis depois
    // do quadro, fora da construção.
    if (_repaintQueued) return;
    _repaintQueued = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _repaintQueued = false;
      if (!_disposed) _inner.forceRepaint();
    });
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  TextSpan _paint({
    required BuildContext context,
    required int index,
    required re.CodeLine codeLine,
    required TextSpan textSpan,
    required TextStyle style,
  }) {
    final highlights = _highlights;
    if (highlights == null) return textSpan;
    return highlightedLine(
      codeLine.text,
      highlights.runs(index),
      style,
      context.eg,
    );
  }

  String get text => _inner.text;

  /// Troca o texto vindo de fora (o disco mudou), com o cursor na mesma linha.
  void replaceText(String text) {
    if (text == _inner.text) return;
    final line = _inner.selection.extentIndex;
    _inner.text = text;
    final last = math.max(0, _inner.lineCount - 1);
    _inner.selection = re.CodeLineSelection.collapsed(
      index: math.min(line, last),
      offset: 0,
    );
  }

  /// O cursor, 1-based.
  ({int line, int column}) get cursor => (
    line: _inner.selection.extentIndex + 1,
    column: _inner.selection.extentOffset + 1,
  );

  /// As linhas selecionadas; nulo sem seleção. Selecionar até o começo da
  /// linha seguinte não a conta.
  LineRange? get selectedLines {
    final s = _inner.selection;
    if (s.isCollapsed) return null;
    final start = math.min(s.baseIndex, s.extentIndex);
    var end = math.max(s.baseIndex, s.extentIndex);
    final endOffset = s.baseIndex > s.extentIndex
        ? s.baseOffset
        : s.extentOffset;
    if (end > start && endOffset == 0) end--;
    return (from: start + 1, to: end + 1);
  }

  /// Põe o cursor no começo da linha [line] (1-based) e a mostra.
  void revealLine(int line) {
    final last = math.max(0, _inner.lineCount - 1);
    _inner.selection = re.CodeLineSelection.collapsed(
      index: (line - 1).clamp(0, last),
      offset: 0,
    );
    _inner.makeCursorCenterIfInvisible();
  }

  /// Solta a seleção, com o cursor onde ela terminava.
  void clearSelection() {
    final s = _inner.selection;
    _inner.selection = re.CodeLineSelection.collapsed(
      index: s.extentIndex,
      offset: s.extentOffset,
    );
  }

  void selectLines(LineRange lines) {
    final last = math.max(0, _inner.lineCount - 1);
    _inner.selectLines(
      (lines.from - 1).clamp(0, last),
      (lines.to - 1).clamp(0, last),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _inner.removeListener(_changed);
    _inner.dispose();
    super.dispose();
  }
}

/// A linha [text] pintada pelos [runs] do core; o que fica entre eles é texto
/// comum. Trecho que passa do fim (a linha mudou e o core ainda não
/// respondeu) é cortado.
@visibleForTesting
TextSpan highlightedLine(
  String text,
  List<CodeRun> runs,
  TextStyle style,
  EgeonColors c,
) {
  if (runs.isEmpty) return TextSpan(text: text, style: style);
  final children = <TextSpan>[];
  var at = 0;
  for (final run in runs) {
    final start = math.max(at, run.column);
    final end = math.min(text.length, run.column + run.length);
    if (start >= end) continue;
    if (start > at) children.add(TextSpan(text: text.substring(at, start)));
    children.add(
      TextSpan(
        text: text.substring(start, end),
        style: tokenStyle(c, run.token),
      ),
    );
    at = end;
  }
  if (at < text.length) children.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: children);
}

/// A cor de cada tipo da tabela da decisão 96; comentário em itálico, como no
/// realce local.
TextStyle tokenStyle(EgeonColors c, CodeToken token) => switch (token) {
  CodeToken.comment => TextStyle(
    color: c.synComment,
    fontStyle: FontStyle.italic,
  ),
  CodeToken.keyword => TextStyle(color: c.synKeyword),
  CodeToken.string => TextStyle(color: c.synString),
  CodeToken.escape => TextStyle(color: c.synEscape),
  CodeToken.number => TextStyle(color: c.synNumber),
  CodeToken.constant => TextStyle(color: c.synConstant),
  CodeToken.function => TextStyle(color: c.synFunction),
  CodeToken.type => TextStyle(color: c.synType),
  CodeToken.variable => TextStyle(color: c.synVariable),
  CodeToken.parameter => TextStyle(color: c.synParameter),
  CodeToken.property => TextStyle(color: c.synProperty),
  CodeToken.builtin => TextStyle(color: c.synBuiltin),
  CodeToken.namespace => TextStyle(color: c.synNamespace),
  CodeToken.macro => TextStyle(color: c.synMacro),
  CodeToken.operator => TextStyle(color: c.synOperator),
  CodeToken.punctuation => TextStyle(color: c.synPunct),
  CodeToken.tag => TextStyle(color: c.synTag),
  CodeToken.attribute => TextStyle(color: c.synAttribute),
  CodeToken.label => TextStyle(color: c.synLabel),
};

/// O editor de código do app (decisão 94), sobre o `re_editor`: só as linhas
/// visíveis montam, o IME (tecla morta, acento) chega pelos deltas, e a margem
/// pinta, por linha, a barra de 2 na cor de quem a escreveu — numa vista
/// própria, nunca por cima do texto (lição do ADR-006). Número de 44 à
/// esquerda, depois a barra e 14 de folga até o texto.
class CodeEditorView extends StatefulWidget {
  const CodeEditorView({
    required this.controller,
    this.language = 'plaintext',
    this.readOnly = false,
    this.fontSize = 13,
    this.lineHeight = 20,
    this.barColor,
    this.lineColor,
    this.selectionOverlay,
    this.panel,
    this.notes = const [],
    this.focusNode,
    this.highlights,
    super.key,
  });

  final CodeEditorController controller;

  /// As cores do core Rust; nulo, o realce local pela [language].
  final CodeHighlights? highlights;

  /// O nome do contrato (`typescript`, `rust`…).
  final String language;
  final bool readOnly;
  final double fontSize;
  final double lineHeight;

  /// A cor da barra na margem da linha [line] (1-based), ou nada.
  final Color? Function(int line)? barColor;

  /// O fundo da linha inteira (a linha nova na tela inteira), ou nada.
  final Color? Function(int line)? lineColor;

  /// O que flutua logo abaixo da seleção (a pastilha de citar).
  final Widget? Function(LineRange lines)? selectionOverlay;

  /// Uma caixa presa às linhas dadas: fica embaixo delas e, sem lugar, em
  /// cima; rolando para longe, encosta na borda em vez de sumir.
  final ({LineRange lines, Widget child})? panel;

  /// O que fica na ponta direita de uma linha.
  final List<({int line, Widget child})> notes;
  final FocusNode? focusNode;

  /// Número (44) + barra (2) + folga (14).
  static const gutterWidth = EgeonEditorSize.gutter;

  @override
  State<CodeEditorView> createState() => _CodeEditorViewState();
}

class _CodeEditorViewState extends State<CodeEditorView> {
  final _visible = ValueNotifier<re.CodeIndicatorValue?>(null);

  /// O mesmo, para o que se monta em cima das linhas: o re_editor avisa no meio
  /// do layout dele, quando já não se pode pedir construção.
  final _placed = ValueNotifier<re.CodeIndicatorValue?>(null);
  re.CodeIndicatorValueNotifier? _source;
  LineRange? _selected;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
    widget.controller.highlights = widget.highlights;
  }

  @override
  void didUpdateWidget(CodeEditorView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
      _selected = widget.controller.selectedLines;
    }
    widget.controller.highlights = widget.highlights;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    _source?.removeListener(_relay);
    _visible.dispose();
    _placed.dispose();
    super.dispose();
  }

  void _onController() {
    final next = widget.controller.selectedLines;
    if (next == _selected) return;
    // O re_editor avisa já no initState dele, no meio da construção.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      _selected = next;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
      return;
    }
    setState(() => _selected = next);
  }

  void _relay() {
    _visible.value = _source?.value;
    if (SchedulerBinding.instance.schedulerPhase !=
        SchedulerPhase.persistentCallbacks) {
      _placed.value = _visible.value;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _placed.value = _visible.value;
    });
  }

  /// O `re_editor` entrega as linhas visíveis só ao construtor da margem: a
  /// faixa de fundo e a pastilha leem a mesma lista daqui.
  void _bind(re.CodeIndicatorValueNotifier notifier) {
    if (identical(notifier, _source)) return;
    _source?.removeListener(_relay);
    _source = notifier..addListener(_relay);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _relay();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final overlay = switch (_selected) {
      final lines? => widget.selectionOverlay?.call(lines),
      null => null,
    };
    return Stack(
      children: [
        if (widget.lineColor != null)
          Positioned.fill(
            child: CustomPaint(
              painter: _LineBands(_visible, widget.lineColor!),
            ),
          ),
        Positioned.fill(
          child: re.CodeEditor(
            controller: widget.controller._inner,
            readOnly: widget.readOnly,
            wordWrap: false,
            autofocus: false,
            focusNode: widget.focusNode,
            padding: const EdgeInsets.only(top: 10, bottom: 10, right: 16),
            style: re.CodeEditorStyle(
              fontSize: widget.fontSize,
              fontHeight: widget.lineHeight / widget.fontSize,
              fontFamily: EgeonType.mono,
              fontFamilyFallback: EgeonType.monoFallback,
              textColor: c.synText,
              backgroundColor: EgeonColors.clear,
              selectionColor: c.editorSelection,
              cursorColor: c.accent,
              cursorLineColor: EgeonColors.clear,
              codeTheme: widget.highlights == null
                  ? _theme(c, widget.language)
                  : null,
            ),
            indicatorBuilder: (context, editing, chunks, notifier) {
              _bind(notifier);
              return _Gutter(
                notifier: notifier,
                barColor: widget.barColor,
                fontSize: widget.fontSize,
                number: c.editorGutter,
                current: c.editorGutterActive,
              );
            },
          ),
        ),
        if (overlay != null)
          ValueListenableBuilder(
            valueListenable: _placed,
            builder: (context, value, child) {
              final lines = _selected;
              if (lines == null || value == null) return const SizedBox();
              for (final p in value.paragraphs) {
                if (p.index == lines.to - 1) {
                  return Positioned(
                    left: CodeEditorView.gutterWidth + 36,
                    top: p.offset.dy + p.height + 6,
                    child: child!,
                  );
                }
              }
              return const SizedBox();
            },
            child: overlay,
          ),
        if (widget.notes.isNotEmpty)
          Positioned.fill(
            child: ValueListenableBuilder(
              valueListenable: _placed,
              builder: (context, value, _) => Stack(
                children: [
                  for (final note in widget.notes)
                    for (final p
                        in value?.paragraphs ??
                            const <re.CodeLineRenderParagraph>[])
                      if (p.index == note.line - 1)
                        Positioned(
                          key: ValueKey('note-line-${note.line}'),
                          right: 16,
                          top: p.offset.dy,
                          height: p.height,
                          child: OverflowBox(
                            fit: OverflowBoxFit.deferToChild,
                            maxHeight: double.infinity,
                            child: note.child,
                          ),
                        ),
                ],
              ),
            ),
          ),
        if (widget.panel case final panel?)
          Positioned.fill(
            child: ValueListenableBuilder(
              valueListenable: _placed,
              builder: (context, value, child) => CustomSingleChildLayout(
                delegate: _PanelPlace(_edges(value, panel.lines)),
                child: child,
              ),
              child: panel.child,
            ),
          ),
      ],
    );
  }
}

/// O topo da primeira linha de [lines] e o pé da última na vista; o que está
/// fora dela conta como a borda.
({double top, double bottom}) _edges(
  re.CodeIndicatorValue? value,
  LineRange lines,
) {
  final shown = value?.paragraphs ?? const <re.CodeLineRenderParagraph>[];
  if (shown.isEmpty) return (top: 0, bottom: 0);
  double edge(int line, {required bool foot}) {
    for (final p in shown) {
      if (p.index == line - 1) return p.offset.dy + (foot ? p.height : 0);
    }
    return line - 1 < shown.first.index ? 0 : double.infinity;
  }

  return (
    top: edge(lines.from, foot: false),
    bottom: edge(lines.to, foot: true),
  );
}

class _PanelPlace extends SingleChildLayoutDelegate {
  const _PanelPlace(this.lines);

  final ({double top, double bottom}) lines;

  static const _gap = 6.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(
        maxWidth: math.max(
          0,
          constraints.maxWidth - CodeEditorView.gutterWidth - 16,
        ),
        maxHeight: constraints.maxHeight,
      );

  @override
  Offset getPositionForChild(Size size, Size child) {
    final below = lines.bottom + _gap;
    final above = lines.top - _gap - child.height;
    final top = below + child.height <= size.height || above < 0
        ? below
        : above;
    return Offset(
      CodeEditorView.gutterWidth,
      top.clamp(0, math.max(0, size.height - child.height)),
    );
  }

  @override
  bool shouldRelayout(_PanelPlace old) => old.lines != lines;
}

class _LineBands extends CustomPainter {
  _LineBands(this.visible, this.colorOf) : super(repaint: visible);

  final ValueNotifier<re.CodeIndicatorValue?> visible;
  final Color? Function(int line) colorOf;

  @override
  void paint(Canvas canvas, Size size) {
    for (final p
        in visible.value?.paragraphs ?? const <re.CodeLineRenderParagraph>[]) {
      final color = colorOf(p.index + 1);
      if (color == null) continue;
      canvas.drawRect(
        Rect.fromLTWH(0, p.offset.dy, size.width, p.height),
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_LineBands old) => old.colorOf != colorOf;
}

class _Gutter extends LeafRenderObjectWidget {
  const _Gutter({
    required this.notifier,
    required this.barColor,
    required this.fontSize,
    required this.number,
    required this.current,
  });

  final re.CodeIndicatorValueNotifier notifier;
  final Color? Function(int line)? barColor;
  final double fontSize;
  final Color number;
  final Color current;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGutter(notifier, barColor, fontSize, number, current);

  @override
  void updateRenderObject(BuildContext context, _RenderGutter render) => render
    ..notifier = notifier
    ..barColor = barColor
    ..fontSize = fontSize
    ..number = number
    ..current = current;
}

class _RenderGutter extends RenderBox {
  _RenderGutter(
    this._notifier,
    this._barColor,
    this._fontSize,
    this._number,
    this._current,
  );

  re.CodeIndicatorValueNotifier _notifier;
  Color? Function(int line)? _barColor;
  double _fontSize;
  Color _number;
  Color _current;
  final _painter = TextPainter(
    textDirection: TextDirection.ltr,
    textAlign: TextAlign.right,
  );

  set notifier(re.CodeIndicatorValueNotifier value) {
    if (identical(value, _notifier)) return;
    if (attached) _notifier.removeListener(markNeedsPaint);
    _notifier = value;
    if (attached) _notifier.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  set barColor(Color? Function(int line)? value) {
    _barColor = value;
    markNeedsPaint();
  }

  set fontSize(double value) {
    _fontSize = value;
    markNeedsPaint();
  }

  set number(Color value) {
    _number = value;
    markNeedsPaint();
  }

  set current(Color value) {
    _current = value;
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _notifier.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _notifier.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void performLayout() =>
      size = Size(CodeEditorView.gutterWidth, constraints.maxHeight);

  @override
  void paint(PaintingContext context, Offset offset) {
    final value = _notifier.value;
    if (value == null) return;
    final canvas = context.canvas;
    for (final p in value.paragraphs) {
      final line = p.index + 1;
      _painter.text = TextSpan(
        text: '$line',
        style: EgeonType.code.copyWith(
          fontSize: _fontSize,
          height: 1,
          color: p.index == value.focusedIndex ? _current : _number,
        ),
      );
      _painter.layout(minWidth: 34, maxWidth: 34);
      final top = offset.dy + p.offset.dy;
      _painter.paint(
        canvas,
        Offset(offset.dx, top + (p.preferredLineHeight - _painter.height) / 2),
      );
      final color = _barColor?.call(line);
      if (color != null) {
        canvas.drawRect(
          Rect.fromLTWH(offset.dx + 44, top, 2, p.height),
          Paint()..color = color,
        );
      }
    }
  }

  @override
  void dispose() {
    _painter.dispose();
    super.dispose();
  }
}

final _modes = <String, Mode>{
  'dart': langDart,
  'rust': langRust,
  'typescript': langTypescript,
  'javascript': langJavascript,
  'json': langJson,
  'yaml': langYaml,
  'toml': langIni,
  'markdown': langMarkdown,
  'python': langPython,
  'go': langGo,
  'swift': langSwift,
  'kotlin': langKotlin,
  'java': langJava,
  'c': langC,
  'cpp': langCpp,
  'shell': langBash,
  'html': langXml,
  'css': langCss,
  'sql': langSql,
};

re.CodeHighlightTheme? _theme(EgeonColors c, String language) {
  final mode = _modes[language];
  if (mode == null) return null;
  TextStyle s(Color color) => TextStyle(color: color);
  final comment = TextStyle(color: c.synComment, fontStyle: FontStyle.italic);
  return re.CodeHighlightTheme(
    languages: {language: re.CodeHighlightThemeMode(mode: mode)},
    theme: {
      'root': s(c.synText),
      'comment': comment,
      'quote': comment,
      'keyword': s(c.synKeyword),
      'doctag': s(c.synKeyword),
      'meta': s(c.synKeyword),
      'formula': s(c.synKeyword),
      'literal': s(c.synConstant),
      'symbol': s(c.synConstant),
      'bullet': s(c.synConstant),
      'attr': s(c.synConstant),
      'string': s(c.synString),
      'regexp': s(c.synString),
      'meta-string': s(c.synString),
      'number': s(c.synNumber),
      'title': s(c.synFunction),
      'title.function_': s(c.synFunction),
      'section': s(c.synFunction),
      'title.class_': s(c.synType),
      'class-title': s(c.synType),
      'type': s(c.synType),
      'built_in': s(c.synType),
      'tag': s(c.synTag),
      'name': s(c.synTag),
      'selector-tag': s(c.synTag),
      'attribute': s(c.synFunction),
      'variable': s(c.synText),
      'params': s(c.synText),
      'punctuation': s(c.synPunct),
      'operator': s(c.synPunct),
      'addition': s(c.diffAddFg),
      'deletion': s(c.diffDelFg),
      'emphasis': const TextStyle(fontStyle: FontStyle.italic),
      'strong': const TextStyle(fontWeight: FontWeight.w600),
    },
  );
}
