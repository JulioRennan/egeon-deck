import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_editor.dart';
import '../../../theme/egeon_preview.dart';
import '../../../theme/egeon_tokens.dart';
import '../../../theme/egeon_type.dart';
import '../../utils/markdown.dart';
import '../eg/eg_icon.dart';
import '../eg/pressable.dart';
import '../eg/tooltip.dart';
import '../md_text.dart';
import 'markdown_document.dart';

export 'markdown_document.dart';

part 'reader_block.dart';
part 'reader_toc.dart';

/// O texto que o usuário selecionou e soltou: o trecho de cada bloco que a
/// seleção cobre, do primeiro ([first]) ao último ([last]).
typedef MarkdownSelection = ({
  String text,
  int first,
  int last,
  Map<int, MdMark> marks,
});

/// Quem monta o leitor por fora: leva a leitura a uma seção, diz a seção do
/// topo e guarda a posição, que o leitor remontado retoma. Trocar o texto
/// não mexe nela.
class MarkdownReaderController {
  MarkdownReaderController({this._offset = 0});

  final _section = ValueNotifier<int>(0);
  double _offset;
  _MarkdownReaderState? _reader;

  /// A seção da leitura (a do topo, ou a do último salto pelo índice).
  ValueListenable<int> get section => _section;

  /// Quanto a leitura está rolada.
  double get offset => _offset;

  /// Leva a leitura à seção [index] de [MarkdownDocument.sections].
  void jumpToSection(int index) => _reader?._jump(index);

  void dispose() => _section.dispose();
}

/// Um markdown só de leitura (decisão 98, artboard PreviewSpec): os blocos
/// numa lista preguiçosa, com a coluna do marcador à esquerda, e o índice
/// "Neste documento" à direita quando cabe. Quem monta decide o resto pelos
/// realces ([marks]), selos ([badgeOf]), o que vai embaixo de um bloco
/// ([belowOf]) e os retornos ([onSelect], [onMarkTap], [onBlock], [onLink]).
class MarkdownReader extends StatefulWidget {
  const MarkdownReader({
    required MarkdownDocument this.document,
    this.controller,
    this.marks = const [],
    this.badgeOf,
    this.belowOf,
    this.onSelect,
    this.onMarkTap,
    this.onBlock,
    this.onLink,
    super.key,
  }) : text = null;

  /// Só o texto: o leitor o lê de novo quando ele muda.
  const MarkdownReader.text(
    String this.text, {
    this.controller,
    this.marks = const [],
    this.badgeOf,
    this.belowOf,
    this.onSelect,
    this.onMarkTap,
    this.onBlock,
    this.onLink,
    super.key,
  }) : document = null;

  final MarkdownDocument? document;
  final String? text;
  final MarkdownReaderController? controller;

  /// Os trechos realçados, em ordem de pintura.
  final List<ReaderMark> marks;

  /// O selo do bloco na coluna do marcador.
  final ReaderBadge? Function(int block)? badgeOf;

  /// O que aparece logo abaixo do bloco, alinhado ao texto (a caixa de
  /// comentário). O clique nele não começa seleção.
  final Widget? Function(BuildContext context, int block)? belowOf;

  /// Soltou o mouse com texto selecionado. Com ele, a seleção fecha ao soltar.
  final ValueChanged<MarkdownSelection>? onSelect;
  final ValueChanged<ReaderMark>? onMarkTap;

  /// O balão do bloco (no hover, e nos selos) e o "Responder" da pergunta.
  /// Nulo, nada disso aparece.
  final ValueChanged<int>? onBlock;

  /// O clique num link, com o endereço como está no texto.
  final ValueChanged<String>? onLink;

  @override
  State<MarkdownReader> createState() => _MarkdownReaderState();
}

class _MarkdownReaderState extends State<MarkdownReader> {
  MarkdownReaderController? _own;
  late MarkdownReaderController _controller;
  late ScrollController _scroll;
  late MarkdownDocument _document;
  final _selection = FocusNode(skipTraversal: true, debugLabel: 'preview');
  final _region = GlobalKey<SelectableRegionState>();
  final _headings = <int, GlobalKey>{};
  final _list = GlobalKey();

  /// A altura de cada bloco já medido (com o que vai embaixo, se houver): a
  /// lista é preguiçosa, e o índice salta para blocos que nunca montaram.
  final _heights = <int, double>{};
  var _tracking = false;

  /// O índice levou a leitura a um título: a seção é a do clique, não a
  /// das que passam no caminho.
  var _settling = false;
  String _selected = '';

  /// Um botão desceu na leitura (fora do que vai embaixo de um bloco): a
  /// soltura dele fecha a seleção. O Flutter entrega a soltura a quem recebeu
  /// a descida, mesmo com o mouse sobre o índice ou fora da janela.
  var _armed = false;

  /// O botão desceu no que vai embaixo de um bloco: não é seleção nova.
  var _inBelow = false;

  /// O que cada bloco tem selecionado, do próprio `SelectableRegion` (sem
  /// comparar texto: lista, tabela, código e alerta desenham mais que o
  /// `plain`).
  final _blockSelections = <int, SelectionListenerNotifier>{};

  SelectionListenerNotifier _selectionOf(int block) =>
      _blockSelections.putIfAbsent(block, SelectionListenerNotifier.new);

  ValueNotifier<int> get _current => _controller._section;

  @override
  void initState() {
    super.initState();
    _document = widget.document ?? MarkdownDocument.parse(widget.text!);
    _attach(widget.controller);
    _scroll = ScrollController(initialScrollOffset: _controller.offset)
      ..addListener(_track);
  }

  void _attach(MarkdownReaderController? given) {
    final controller = given ?? (_own ??= MarkdownReaderController());
    controller._reader = this;
    _controller = controller;
  }

  @override
  void didUpdateWidget(MarkdownReader old) {
    super.didUpdateWidget(old);
    if (widget.document case final document?) {
      _document = document;
    } else if (widget.text != _document.text) {
      _document = MarkdownDocument.parse(widget.text!);
    }
    if (old.controller != widget.controller) {
      if (_controller._reader == this) _controller._reader = null;
      _attach(widget.controller);
    }
    final count = _document.blocks.length;
    for (final block in [..._blockSelections.keys]) {
      if (block >= count) {
        // A vista desmonta o listener deste bloco neste mesmo quadro.
        final gone = _blockSelections.remove(block)!;
        WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
      }
    }
  }

  @override
  void dispose() {
    for (final n in _blockSelections.values) {
      n.dispose();
    }
    if (_controller._reader == this) _controller._reader = null;
    _own?.dispose();
    _scroll.dispose();
    _selection.dispose();
    super.dispose();
  }

  GlobalKey _keyOf(int block) => _headings.putIfAbsent(block, GlobalKey.new);

  /// A rolagem pede a seção do topo uma vez por quadro, depois do layout.
  void _track() {
    _controller._offset = _scroll.offset;
    if (_tracking || _settling) return;
    _tracking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tracking = false;
      if (mounted) _current.value = _sectionAtTop();
    });
  }

  /// O bloco no topo da leitura, pelos filhos montados da lista (só os da
  /// tela), e a seção dele por busca binária nos títulos.
  int _sectionAtTop() {
    final sliver = _list.currentContext?.findRenderObject();
    if (sliver is! RenderSliverMultiBoxAdaptor || !sliver.attached) {
      return _current.value;
    }
    final top = sliver.constraints.scrollOffset + 48;
    var block = 0;
    for (var child = sliver.firstChild; child != null;) {
      final data = child.parentData! as SliverMultiBoxAdaptorParentData;
      if (child.hasSize) _heights[data.index!] = child.size.height;
      if ((data.layoutOffset ?? 0) <= top) block = data.index!;
      child = sliver.childAfter(child);
    }
    final sections = _document.sections;
    var low = 0;
    var high = sections.length - 1;
    var found = 0;
    while (low <= high) {
      final mid = (low + high) >> 1;
      if (sections[mid].block <= block) {
        found = mid;
        low = mid + 1;
      } else {
        high = mid - 1;
      }
    }
    return found;
  }

  /// O índice leva ao título: pela altura medida (a média para os blocos
  /// que nunca montaram) e, montado o título, acerta nele.
  void _jump(int section) {
    final sections = _document.sections;
    if (section < 0 || section >= sections.length) return;
    final block = sections[section].block;
    _settling = true;
    _current.value = section;
    void settled() => _settling = false;
    if (_headings[block]?.currentContext case final built?) {
      unawaited(
        Scrollable.ensureVisible(
          built,
          duration: EgeonMotion.base,
          curve: Curves.easeOut,
        ).whenComplete(settled),
      );
      return;
    }
    var tries = 5;
    void approach() {
      if (!mounted || !_scroll.hasClients) return settled();
      if (_headings[block]?.currentContext case final built?) {
        Scrollable.ensureVisible(built);
        return settled();
      }
      _measureMounted();
      final position = _scroll.position;
      _scroll.jumpTo(_offsetOf(block).clamp(0, position.maxScrollExtent));
      if (--tries > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => approach());
        WidgetsBinding.instance.ensureVisualUpdate();
      } else {
        settled();
      }
    }

    approach();
  }

  /// Guarda a altura dos blocos montados agora.
  void _measureMounted() {
    final sliver = _list.currentContext?.findRenderObject();
    if (sliver is! RenderSliverMultiBoxAdaptor || !sliver.attached) return;
    for (var child = sliver.firstChild; child != null;) {
      final data = child.parentData! as SliverMultiBoxAdaptorParentData;
      if (child.hasSize) _heights[data.index!] = child.size.height;
      child = sliver.childAfter(child);
    }
  }

  /// Onde começa o bloco [block]: as alturas medidas e, para as que nunca
  /// se mediram, a média.
  double _offsetOf(int block) {
    final known = _heights.values;
    final average = known.isEmpty
        ? EgeonPreviewSize.blockGap * 4
        : known.fold<double>(0, (a, b) => a + b) / known.length;
    var offset = EgeonPreviewSize.readPadding.top;
    for (var i = 0; i < block; i++) {
      offset += _heights[i] ?? average;
    }
    return offset;
  }

  /// Um botão desceu na leitura. O que vai embaixo de um bloco fica dentro
  /// dela e avisa antes (o `Listener` mais fundo recebe primeiro), no mesmo
  /// evento.
  void _pressed() {
    if (_inBelow) {
      _inBelow = false;
      return;
    }
    _armed = true;
    // A seleção anterior não vale para este gesto, nem se a região só a
    // limpar depois.
    _selected = '';
  }

  void _lifted({required bool released}) {
    if (!_armed) return;
    _armed = false;
    if (released) _released();
  }

  /// Soltou o mouse com texto selecionado: entrega o trecho de cada bloco.
  void _released() {
    final onSelect = widget.onSelect;
    if (onSelect == null) return;
    // A seleção fecha depois deste evento; o quadro seguinte a lê. Sem
    // pedir o quadro, ninguém o pede: a caixa só abria no próximo hover.
    WidgetsBinding.instance.ensureVisualUpdate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final selected = _selected.trim();
      if (selected.isEmpty) return;
      final blocks = _document.blocks;
      final ranges = <int, SelectedContentRange>{
        for (final (i, _) in blocks.indexed)
          if (_blockSelections[i] case final n?
              when n.registered &&
                  n.selection.status == SelectionStatus.uncollapsed)
            i: ?n.selection.range,
      };
      if (ranges.isEmpty) return;
      final keys = ranges.keys.toList()..sort();
      // O trecho marcado no bloco vem do texto quando ele bate com o
      // `plain`; senão, o pedaço que a seleção cobre do bloco.
      final found = locateSelection([
        for (final b in blocks) b.block,
      ], selected);
      onSelect((
        text: selected,
        first: keys.first,
        last: keys.last,
        marks: {
          for (final i in keys)
            i:
                found?.marks[i] ??
                _clamp(ranges[i]!, blocks[i].block.plain.length),
        },
      ));
      _region.currentState?.clearSelection();
    });
  }

  static MdMark _clamp(SelectedContentRange range, int length) {
    final a = range.startOffset < range.endOffset
        ? range.startOffset
        : range.endOffset;
    final b = range.startOffset < range.endOffset
        ? range.endOffset
        : range.startOffset;
    return (start: a.clamp(0, length), end: b.clamp(0, length));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final document = _document;
    final style = MdStyle.document(c);
    final marksOf = <int, List<ReaderMark>>{};
    for (final mark in widget.marks) {
      (marksOf[mark.block] ??= []).add(mark);
    }
    Widget item(int i) {
      final b = document.blocks[i];
      final row = SelectionListener(
        selectionNotifier: _selectionOf(i),
        child: _BlockRow(
          key: b.block is MdHeading ? _keyOf(i) : null,
          block: b.block,
          style: style,
          top: _topGap(b.block, i),
          bottom: _bottomGap(b.block),
          badge: widget.badgeOf?.call(i),
          marks: marksOf[i] ?? const [],
          onMarkTap: widget.onMarkTap,
          onBlock: widget.onBlock == null ? null : () => widget.onBlock!(i),
          onLink: widget.onLink,
        ),
      );
      final below = widget.belowOf?.call(context, i);
      // A linha fica sempre no mesmo lugar da Column: trocar a forma do item
      // ao abrir o que vai embaixo recriaria o SelectionListener com o mesmo
      // notifier.
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          if (below != null)
            Listener(
              onPointerDown: (_) => _inBelow = true,
              child: SelectionContainer.disabled(
                child: Padding(
                  padding: const EdgeInsets.only(
                    left: EgeonPreviewSize.markerOffset,
                  ),
                  child: below,
                ),
              ),
            ),
        ],
      );
    }

    // Uma lista preguiçosa: só os blocos da tela se montam, medem e pintam
    // (cada um atrás do próprio RepaintBoundary). A seleção vale entre os
    // blocos montados, como numa lista de chat.
    final reading = Listener(
      onPointerDown: (_) => _pressed(),
      onPointerUp: (_) => _lifted(released: true),
      onPointerCancel: (_) => _lifted(released: false),
      child: SelectableRegion(
        key: _region,
        focusNode: _selection,
        selectionControls: emptyTextSelectionControls,
        onSelectionChanged: (content) => _selected = content?.plainText ?? '',
        child: CustomScrollView(
          key: const ValueKey('preview-scroll'),
          controller: _scroll,
          slivers: [
            SliverPadding(
              key: const ValueKey('preview-reading'),
              // O marcador ocupa os 30 da esquerda de cada bloco.
              padding: EgeonPreviewSize.readPadding.copyWith(
                left:
                    EgeonPreviewSize.readPadding.left -
                    EgeonPreviewSize.markerOffset,
              ),
              sliver: SliverList(
                key: _list,
                delegate: SliverChildBuilderDelegate(
                  (context, i) => item(i),
                  childCount: document.blocks.length,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final toc =
            document.sections.isNotEmpty &&
            constraints.maxWidth >=
                EgeonPreviewSize.readMin + EgeonPreviewSize.toc;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: reading),
            if (toc)
              _Toc(
                sections: document.sections,
                current: _current,
                onJump: _jump,
              ),
          ],
        );
      },
    );
  }

  double _topGap(MdBlock block, int index) => switch (block) {
    MdHeading(:final level) when level > 1 && index > 0 =>
      EgeonPreviewSize.sectionGap - EgeonPreviewSize.blockGap,
    _ => 0,
  };

  double _bottomGap(MdBlock block) => switch (block) {
    MdHeading(level: 1) => EgeonPreviewSize.blockGap,
    MdHeading() => EgeonPreviewSize.headingGap,
    MdBullet() || MdNumbered() => EgeonSpace.s1,
    _ => EgeonPreviewSize.blockGap,
  };
}
