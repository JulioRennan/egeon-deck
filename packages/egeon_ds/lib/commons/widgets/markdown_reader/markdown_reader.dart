import 'dart:async';
import 'dart:math' as math;

import 'package:egeon_client/commons/utils/markdown.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../../../theme/egeon_colors.dart';
import '../../../theme/egeon_editor.dart';
import '../../../theme/egeon_preview.dart';
import '../../../theme/egeon_tokens.dart';
import '../../../theme/egeon_type.dart';
import '../eg/eg_icon.dart';
import '../eg/menu.dart';
import '../eg/pressable.dart';
import '../eg/spinner.dart';
import '../eg/tooltip.dart';
import '../md_text.dart';
import 'markdown_document.dart';

export 'markdown_document.dart';
export 'sent_badges.dart';

part 'reader_arrival.dart';
part 'reader_block.dart';
part 'reader_settle.dart';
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
/// não mexe nela, a não ser seguindo a escrita ([follow]).
class MarkdownReaderController {
  MarkdownReaderController({this._offset = 0, this._follow = false});

  final _section = ValueNotifier<int>(0);
  late final _following = ValueNotifier<bool>(_follow);
  double _offset;
  bool _follow;
  var _paused = false;
  _MarkdownReaderState? _reader;

  /// O que se lia quando a tela saiu: ao voltar, o que mudou nesse meio tempo
  /// também se destaca.
  MarkdownDocument? _left;

  /// Segue a escrita (decisão 100): a cada texto novo, a leitura vai ao
  /// primeiro bloco que mudou. Rolar por conta própria pausa, até a leitura
  /// voltar ao fim do documento ou ao bloco da última mudança.
  bool get follow => _follow;
  set follow(bool value) {
    if (value == _follow) return;
    _follow = value;
    _paused = false;
    _sync();
  }

  /// Seguindo agora: [follow] ligado e sem pausa.
  ValueListenable<bool> get following => _following;

  void _pause(bool paused) {
    if (paused == _paused) return;
    _paused = paused;
    _sync();
  }

  void _sync() => _following.value = _follow && !_paused;

  /// A seção da leitura (a do topo, ou a do último salto pelo índice).
  ValueListenable<int> get section => _section;

  /// Quanto a leitura está rolada.
  double get offset => _offset;

  /// Leva a leitura à seção [index] de [MarkdownDocument.sections]; quem
  /// escolhe onde ler pausa o seguir.
  void jumpToSection(int index) => _reader?._jump(index);

  /// Leva o bloco [block] à vista (o comentário escolhido numa lista); ele
  /// fica onde está se já se vê. Também pausa o seguir.
  void showBlock(int block) => _reader?._show(block);

  /// Larga o trecho que o dedo escolheu.
  void clearSelection() => _reader?._region.currentState?.clearSelection();

  void dispose() {
    _section.dispose();
    _following.dispose();
  }
}

/// Como o leitor se arruma na tela.
class ReaderFrame {
  /// Na mesa: a coluna do marcador à esquerda, o texto que o mouse seleciona e
  /// o índice ao lado, quando cabe.
  const ReaderFrame.desk()
    : touch = false,
      padding = EgeonPreviewSize.readPadding,
      marker = EgeonPreviewSize.markerOffset,
      itemGap = EgeonSpace.s1,
      handles = null,
      magnifier = TextMagnifierConfiguration.disabled;

  /// Na mão (decisão 152): letra maior e a largura toda para o texto, que o
  /// dedo rola. Com [MarkdownReader.onSelect], segurar escolhe um trecho, que
  /// as alças ([handles]) ajustam sob a lupa ([magnifier]). O selo de um bloco
  /// fica na margem, e não há índice: quem monta faz o dele com
  /// [MarkdownDocument.sections] e o controller.
  const ReaderFrame.touch({
    this.padding = EgeonPreviewSize.touchPadding,
    this.handles,
    this.magnifier = TextMagnifierConfiguration.disabled,
  }) : touch = true,
       marker = EgeonSpace.s5,
       itemGap = EgeonPreviewSize.touchItemGap;

  final bool touch;
  final EdgeInsets padding;

  /// A largura da coluna do marcador, à esquerda do texto e dentro da margem.
  final double marker;
  final double itemGap;
  final TextSelectionControls? handles;
  final TextMagnifierConfiguration magnifier;

  MdStyle _style(EgeonColors c) =>
      touch ? MdStyle.touch(c) : MdStyle.document(c);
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
    this.frame = const ReaderFrame.desk(),
    this.marks = const [],
    this.badgeOf,
    this.belowOf,
    this.onSelect,
    this.onUnselect,
    this.onMarkTap,
    this.onBlock,
    this.onLink,
    this.onNumber,
    this.showsChanges = false,
    super.key,
  }) : text = null;

  /// Só o texto: o leitor o lê de novo quando ele muda.
  const MarkdownReader.text(
    String this.text, {
    this.controller,
    this.frame = const ReaderFrame.desk(),
    this.marks = const [],
    this.badgeOf,
    this.belowOf,
    this.onSelect,
    this.onUnselect,
    this.onMarkTap,
    this.onBlock,
    this.onLink,
    this.onNumber,
    this.showsChanges = false,
    super.key,
  }) : document = null;

  final MarkdownDocument? document;
  final String? text;
  final MarkdownReaderController? controller;
  final ReaderFrame frame;

  /// Os trechos realçados, em ordem de pintura.
  final List<ReaderMark> marks;

  /// O selo do bloco na coluna do marcador.
  final ReaderBadge? Function(int block)? badgeOf;

  /// O que aparece logo abaixo do bloco, alinhado ao texto (a caixa de
  /// comentário). O clique nele não começa seleção.
  final Widget? Function(BuildContext context, int block)? belowOf;

  /// Soltou o mouse com texto selecionado: a seleção fecha ao soltar. Na mão,
  /// ela fica acesa, e isto vem de novo a cada ajuste das alças.
  final ValueChanged<MarkdownSelection>? onSelect;

  /// Na mão, a seleção acabou: tocou fora dela, ou o foco foi para outro lugar.
  final VoidCallback? onUnselect;
  final ValueChanged<ReaderMark>? onMarkTap;

  /// O balão do bloco (no hover, e nos selos) e o "Responder" da pergunta.
  /// Nulo, nada disso aparece.
  final ValueChanged<int>? onBlock;

  /// O clique num link, com o endereço como está no texto.
  final ValueChanged<String>? onLink;

  /// O clique no selo numerado ([ReaderNumbers]): o número escolhido, um só
  /// direto, vários pelo menu.
  final ValueChanged<int>? onNumber;

  /// Destaca o que muda mesmo sem seguir a escrita: há um pedido feito nele.
  final bool showsChanges;

  @override
  State<MarkdownReader> createState() => _MarkdownReaderState();
}

class _MarkdownReaderState extends State<MarkdownReader> {
  MarkdownReaderController? _own;
  late MarkdownReaderController _controller;
  late ScrollController _scroll;
  late MarkdownDocument _document;
  final _selection = FocusNode(skipTraversal: true, debugLabel: 'preview');

  /// Rolagens do próprio leitor em curso (seguir a escrita, o índice): não
  /// são do usuário e não pausam o seguir.
  var _driving = 0;

  /// O bloco da última mudança seguida: voltar a ele retoma o seguir.
  int? _lastChange;

  /// Os blocos que o agente acabou de escrever, com a chegada de cada um
  /// (um número novo a cada versão), até ela acabar.
  final _arrivals = <int, int>{};
  var _stamp = 0;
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

  /// Na mão, onde está o trecho que se comenta, na rolagem: quando uma folha ou
  /// o teclado encolhe a leitura, ele continua à vista. Rolar o larga.
  ({double top, double bottom})? Function()? _held;
  double? _view;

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
    if (_controller._left case final left? when _shows) _arrive(left);
    _scroll = ScrollController(initialScrollOffset: _controller.offset)
      ..addListener(_track);
  }

  void _attach(MarkdownReaderController? given) {
    final controller = given ?? (_own ??= MarkdownReaderController());
    controller._reader = this;
    controller._sync();
    _controller = controller;
  }

  @override
  void didUpdateWidget(MarkdownReader old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (_controller._reader == this) _controller._reader = null;
      _attach(widget.controller);
    }
    final before = _document;
    if (widget.document case final document?) {
      _document = document;
    } else if (widget.text != _document.text) {
      _document = MarkdownDocument.parse(widget.text!);
    }
    if (!identical(before, _document)) _rewritten(before);
    final count = _document.blocks.length;
    for (final block in [..._blockSelections.keys]) {
      if (block >= count) {
        // A vista desmonta o listener deste bloco neste mesmo quadro.
        final gone = _blockSelections.remove(block)!;
        WidgetsBinding.instance.addPostFrameCallback((_) => gone.dispose());
      }
    }
  }

  /// Os trechos acesos pelo mouse, de todos os blocos juntos.
  final _lit = ValueNotifier<List<Object>>(const []);

  @override
  void dispose() {
    for (final n in _blockSelections.values) {
      n.dispose();
    }
    _lit.dispose();
    if (_controller._reader == this) {
      _controller
        .._reader = null
        .._left = _document;
    }
    _own?.dispose();
    _scroll.dispose();
    _selection.dispose();
    super.dispose();
  }

  GlobalKey _keyOf(int block) => _headings.putIfAbsent(block, GlobalKey.new);

  /// A rolagem pede a seção do topo uma vez por quadro, depois do layout.
  void _track() {
    _controller._offset = _scroll.offset;
    if (_tracking) return;
    _tracking = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _tracking = false;
      if (!mounted) return;
      if (!_settling) _current.value = _sectionAtTop();
      if (_controller._paused && _driving == 0 && _backOnTrack()) {
        _controller._pause(false);
      }
    });
  }

  /// A leitura voltou ao fim do documento ou ao bloco da última mudança.
  bool _backOnTrack() {
    if (!_scroll.hasClients) return false;
    final position = _scroll.position;
    if (position.extentAfter <= _endSlack) return true;
    final block = _lastChange;
    if (block == null) return false;
    final top = _mountedTop(block);
    return top != null &&
        top >= position.pixels &&
        top < position.pixels + position.viewportDimension;
  }

  /// Quanto do fim ainda conta como "no fim".
  static const _endSlack = 4.0;

  /// O usuário rolou (roda, trackpad, arrasto): o seguir pausa.
  bool _onUserScroll(UserScrollNotification n) {
    if (_driving == 0 && n.direction != ScrollDirection.idle) {
      _controller._pause(true);
      _held = null;
    }
    return false;
  }

  bool _onMetrics(ScrollMetricsNotification n) {
    if (n.depth != 0) return false;
    final before = _view;
    final view = _view = n.metrics.viewportDimension;
    if (_held != null && before != null && view < before) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _keepHeld());
      WidgetsBinding.instance.ensureVisualUpdate();
    }
    return false;
  }

  void _keepHeld() {
    final span = _held?.call();
    if (!mounted || span == null || !_scroll.hasClients) return;
    final position = _scroll.position;
    const air = EgeonPreviewSize.touchHeld;
    final low = span.bottom + air - position.viewportDimension;
    if (low <= position.pixels) return;
    final target = math
        .min(low, math.max(span.top - air, position.pixels))
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    _drive(() => _scroll.jumpTo(target));
  }

  /// O começo do bloco, quando não se sabe em que ponto dele está o trecho.
  void _hold(int block) => _held = () => switch (_mountedTop(block)) {
    null => null,
    final top => (top: top, bottom: top + EgeonPreviewSize.markerOffset),
  };

  void _holdSelection() {
    final region = _region.currentState;
    if (region == null || !_scroll.hasClients) return;
    final points = region.selectionEndpoints;
    final top = _scroll.offset + points.first.point.dy;
    final bottom = _scroll.offset + points.last.point.dy;
    _held = () => (top: top - EgeonPreviewSize.markerOffset, bottom: bottom);
  }

  bool get _shows => _controller.follow || widget.showsChanges;

  /// O texto mudou: seguindo a escrita, a leitura vai ao primeiro bloco que
  /// mudou. Quem estava no fim antes da mudança volta a seguir.
  void _rewritten(MarkdownDocument before) {
    if (!_shows) return;
    final block = _document.firstChangeFrom(before);
    if (block == null) return;
    _arrive(before);
    if (!_controller.follow) return;
    _lastChange = block;
    if (_controller._paused &&
        _scroll.hasClients &&
        _scroll.position.extentAfter <= _endSlack) {
      _controller._pause(false);
    }
    if (_controller._paused) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_controller._paused) _reveal(block);
    });
  }

  /// Os blocos novos ou mudados entram; os que ainda chegavam de antes
  /// acompanham o lugar deles, que muda com o que entrou ou saiu acima.
  void _arrive(MarkdownDocument before) {
    final previous = {..._arrivals};
    final stamp = ++_stamp;
    _arrivals.clear();
    for (final (i, j) in _document.matchFrom(before).indexed) {
      if (j == null) {
        _arrivals[i] = stamp;
      } else if (previous[j] case final running?) {
        _arrivals[i] = running;
      }
    }
  }

  void _arrived(int block, int stamp) {
    if (_arrivals[block] == stamp) _arrivals.remove(block);
  }

  /// Onde começa o bloco [block] na rolagem, se ele está montado.
  double? _mountedTop(int block) {
    final sliver = _list.currentContext?.findRenderObject();
    if (sliver is! RenderSliverMultiBoxAdaptor || !sliver.attached) {
      return null;
    }
    for (var child = sliver.firstChild; child != null;) {
      final data = child.parentData! as SliverMultiBoxAdaptorParentData;
      if (data.index == block) {
        return widget.frame.padding.top + (data.layoutOffset ?? 0);
      }
      child = sliver.childAfter(child);
    }
    return null;
  }

  /// Rola o leitor sem que conte como gesto do usuário.
  void _drive(void Function() scroll) {
    _driving++;
    try {
      scroll();
    } finally {
      _driving--;
    }
  }

  /// Mostra o bloco [block]: na tela, fica onde está; fora, sobe a um quinto
  /// da altura. Bloco nunca montado vai pela altura estimada e acerta quando
  /// monta, como o índice.
  void _reveal(int block) {
    var tries = 5;
    void approach() {
      if (!mounted || !_scroll.hasClients) return;
      final position = _scroll.position;
      final view = position.viewportDimension;
      final top = _mountedTop(block);
      if (top != null) {
        if (top >= position.pixels &&
            top <= position.pixels + view * EgeonPreviewSize.followBand) {
          return;
        }
        final target = (top - view * EgeonPreviewSize.followAnchor).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        _driving++;
        unawaited(
          _scroll
              .animateTo(
                target,
                duration: EgeonMotion.base,
                curve: Curves.easeOut,
              )
              .whenComplete(() => _driving--),
        );
        return;
      }
      _measureMounted();
      _drive(
        () => _scroll.jumpTo(
          _offsetOf(block)
              .clamp(position.minScrollExtent, position.maxScrollExtent),
        ),
      );
      if (--tries > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => approach());
        WidgetsBinding.instance.ensureVisualUpdate();
      }
    }

    approach();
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

  void _show(int block) {
    if (block < 0 || block >= _document.blocks.length) return;
    if (_controller.follow) _controller._pause(true);
    if (widget.frame.touch) _hold(block);
    _reveal(block);
  }

  /// O índice leva ao título: pela altura medida (a média para os blocos
  /// que nunca montaram) e, montado o título, acerta nele.
  void _jump(int section) {
    final sections = _document.sections;
    if (section < 0 || section >= sections.length) return;
    final block = sections[section].block;
    // Quem escolhe onde ler sai do seguir a escrita.
    if (_controller.follow) _controller._pause(true);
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
    var offset = widget.frame.padding.top;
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

  /// O clique num trecho destacado: ele é o gesto inteiro, e a seleção que
  /// o botão começou não vira trecho novo (o bloco se refaz com a caixa).
  void _markTapped(ReaderMark mark) {
    _armed = false;
    _region.currentState?.clearSelection();
    if (widget.frame.touch) _hold(mark.block);
    widget.onMarkTap!(mark);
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
      final covered = {
        for (final i in keys)
          i: _clamp(ranges[i]!, blocks[i].block.plain.length),
      };
      final pieces = [
        for (final MapEntry(key: i, value: mark) in covered.entries)
          blocks[i].block.plain.substring(mark.start, mark.end),
      ];
      // O que a seleção cobre de cada bloco é o trecho exato quando ele
      // desenha só o `plain`; lista, tabela e código desenham mais, e aí vale
      // o texto, onde ele for achado.
      final exact = _bare(pieces.join()) == _bare(selected);
      final found = exact
          ? null
          : locateSelection([for (final b in blocks) b.block], selected);
      final touch = widget.frame.touch;
      if (touch) {
        _holdSelection();
        // Quem escolhe um trecho não quer que a escrita o leve embora.
        if (_controller.follow) _controller._pause(true);
      }
      onSelect((
        // O Flutter cola um bloco no outro sem nada no meio.
        text: exact && pieces.length > 1 ? pieces.join('\n') : selected,
        first: keys.first,
        last: keys.last,
        marks: {
          for (final MapEntry(key: i, value: mark) in covered.entries)
            i: found?.marks[i] ?? mark,
        },
      ));
      if (!touch) _region.currentState?.clearSelection();
    });
  }

  static String _bare(String text) => text.replaceAll(RegExp(r'\s+'), '');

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
    final frame = widget.frame;
    final style = frame._style(c);
    final selectable = !frame.touch || widget.onSelect != null;
    final marksOf = <int, List<ReaderMark>>{};
    final spans = <Object, ({int first, int last, Color tint})>{};
    for (final mark in widget.marks) {
      (marksOf[mark.block] ??= []).add(mark);
      if ((mark.id, mark.tint) case (final id?, final tint?)) {
        final was = spans[id];
        spans[id] = (
          first: was == null ? mark.block : math.min(was.first, mark.block),
          last: was == null ? mark.block : math.max(was.last, mark.block),
          tint: tint,
        );
      }
    }
    // A faixa vai do primeiro ao último bloco de cada comentário: num de
    // vários blocos, mostra que é um só.
    final railsOf = <int, List<_Rail>>{};
    for (final MapEntry(key: id, value: span) in spans.entries) {
      for (var i = span.first; i <= span.last; i++) {
        (railsOf[i] ??= []).add((
          id: id,
          tint: span.tint,
          start: i == span.first,
          end: i == span.last,
        ));
      }
    }
    Widget item(int i) {
      final b = document.blocks[i];
      final read = _BlockRow(
        key: b.block is MdHeading ? _keyOf(i) : null,
        block: b.block,
        style: style,
        marker: frame.marker,
        touch: frame.touch,
        top: _topGap(b.block, i),
        bottom: _bottomGap(b.block),
        badge: widget.badgeOf?.call(i),
        marks: marksOf[i] ?? const [],
        onMarkTap: widget.onMarkTap == null ? null : _markTapped,
        onBlock: widget.onBlock == null ? null : () => widget.onBlock!(i),
        onLink: widget.onLink,
        arrival: _arrivals[i],
        onArrived: (stamp) => _arrived(i, stamp),
        onNumber: widget.onNumber,
        lit: _lit,
        rails: railsOf[i] ?? const [],
      );
      final row = selectable
          ? SelectionListener(selectionNotifier: _selectionOf(i), child: read)
          : read;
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
                  padding: EdgeInsets.only(left: frame.marker),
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
    final page = NotificationListener<UserScrollNotification>(
      onNotification: _onUserScroll,
      child: CustomScrollView(
        key: const ValueKey('preview-scroll'),
        controller: _scroll,
        slivers: [
          SliverPadding(
            key: const ValueKey('preview-reading'),
            // O marcador ocupa a ponta esquerda de cada bloco, na margem.
            padding: frame.padding.copyWith(
              left: frame.padding.left - frame.marker,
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
    );
    if (frame.touch) {
      final held = NotificationListener<ScrollMetricsNotification>(
        onNotification: _onMetrics,
        child: page,
      );
      if (!selectable) return held;
      return SelectableRegion(
        key: _region,
        focusNode: _selection,
        selectionControls: frame.handles ?? emptyTextSelectionControls,
        magnifierConfiguration: frame.magnifier,
        // As opções são de quem monta; o Flutter exige um menu, e este não
        // mostra nada.
        contextMenuBuilder: (_, _) => const SizedBox.shrink(),
        onSelectionChanged: (content) {
          _selected = content?.plainText ?? '';
          if (_selected.isEmpty) widget.onUnselect?.call();
        },
        child: _Settle(onSettled: _released, child: held),
      );
    }
    final reading = Listener(
      onPointerDown: (_) => _pressed(),
      onPointerUp: (_) => _lifted(released: true),
      onPointerCancel: (_) => _lifted(released: false),
      child: SelectableRegion(
        key: _region,
        focusNode: _selection,
        selectionControls: emptyTextSelectionControls,
        onSelectionChanged: (content) => _selected = content?.plainText ?? '',
        child: page,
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
    MdBullet() || MdNumbered() => widget.frame.itemGap,
    _ => EgeonPreviewSize.blockGap,
  };
}
