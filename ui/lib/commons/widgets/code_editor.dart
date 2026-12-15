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

/// Um trecho de linhas selecionado, 1-based, `to` incluso.
typedef LineRange = ({int from, int to});

/// O texto de um [CodeEditorView]: embrulha o controlador do `re_editor`
/// para nenhuma feature importar a biblioteca.
class CodeEditorController extends ChangeNotifier {
  CodeEditorController(String text)
    : _inner = re.CodeLineEditingController.fromText(
        text,
        re.CodeLineOptions(
          lineBreak: text.contains('\r\n')
              ? re.TextLineBreak.crlf
              : re.TextLineBreak.lf,
        ),
      ) {
    _lines = _inner.codeLines;
    _inner.addListener(_changed);
  }

  final re.CodeLineEditingController _inner;
  late re.CodeLines _lines;
  int _textRevision = 0;

  /// Muda só quando o texto muda (não a cada movimento do cursor): quem
  /// guarda o buffer compara isto antes de ler o [text] inteiro.
  int get textRevision => _textRevision;

  void _changed() {
    if (!identical(_inner.codeLines, _lines)) {
      _lines = _inner.codeLines;
      _textRevision++;
    }
    notifyListeners();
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

  void selectLines(LineRange lines) {
    final last = math.max(0, _inner.lineCount - 1);
    _inner.selectLines(
      (lines.from - 1).clamp(0, last),
      (lines.to - 1).clamp(0, last),
    );
  }

  @override
  void dispose() {
    _inner.removeListener(_changed);
    _inner.dispose();
    super.dispose();
  }
}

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
    this.focusNode,
    super.key,
  });

  final CodeEditorController controller;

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
  final FocusNode? focusNode;

  /// Número (44) + barra (2) + folga (14).
  static const gutterWidth = EgeonEditorSize.gutter;

  @override
  State<CodeEditorView> createState() => _CodeEditorViewState();
}

class _CodeEditorViewState extends State<CodeEditorView> {
  final _visible = ValueNotifier<re.CodeIndicatorValue?>(null);
  re.CodeIndicatorValueNotifier? _source;
  LineRange? _selected;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onController);
  }

  @override
  void didUpdateWidget(CodeEditorView old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.removeListener(_onController);
      widget.controller.addListener(_onController);
      _selected = widget.controller.selectedLines;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onController);
    _source?.removeListener(_relay);
    _visible.dispose();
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

  void _relay() => _visible.value = _source?.value;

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
              codeTheme: _theme(c, widget.language),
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
            valueListenable: _visible,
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
      ],
    );
  }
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
