import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/icon_data.dart';
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/voice_words.dart';
import '../cubit/voice_cubit.dart';
import '../cubit/voice_words_cubit.dart';
import 'voice_word_fields.dart';

/// A conversa, com o texto selecionável: selecionada uma palavra que a voz
/// erra, oferece corrigir a pronúncia ali mesmo. Sem voz no computador é só a
/// seleção.
class PronounceableRegion extends StatefulWidget {
  const PronounceableRegion({
    required this.focusNode,
    required this.child,
    super.key,
  });

  final FocusNode focusNode;
  final Widget child;

  @override
  State<PronounceableRegion> createState() => _PronounceableRegionState();
}

class _PronounceableRegionState extends State<PronounceableRegion> {
  final _region = GlobalKey<SelectableRegionState>();
  String _selected = '';
  Layer? _offer;

  @override
  void dispose() {
    _withdraw();
    super.dispose();
  }

  void _withdraw() {
    _offer?.close();
    _offer = null;
  }

  void _changed(String selected) {
    _selected = selected;
    if (selected.isEmpty) _withdraw();
  }

  /// A seleção só está pronta no quadro seguinte ao da soltura.
  void _lifted() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final word = VoiceWord.pick(_selected);
    final region = _region.currentState;
    if (word == null ||
        region == null ||
        context.read<VoiceWordsCubit>().state is! VoiceWordsShown) {
      return;
    }
    final anchors = region.contextMenuAnchors;
    final top = anchors.primaryAnchor;
    final anchor = Rect.fromPoints(top, anchors.secondaryAnchor ?? top);
    _withdraw();
    _offer = showLayer(
      context,
      passThrough: true,
      dismissOnOutside: false,
      builder: (context, layer) => CustomSingleChildLayout(
        delegate: _Above(anchor),
        child: IntrinsicWidth(
          child: Button(
            label: 'Corrigir pronúncia',
            icon: EgIcons.wave,
            size: ButtonSize.sm,
            onPressed: () => _fix(word, anchor),
          ),
        ),
      ),
    );
  });

  void _fix(String word, Rect anchor) {
    _withdraw();
    final words = context.read<VoiceWordsCubit>();
    final voice = context.read<VoiceCubit>();
    // Ouve-se na voz com que se está conversando.
    if (voice.state case VoiceOpen(:final conversation)) {
      words.chooseVoice(conversation.voice);
    }
    final c = context.eg;
    final closed = Completer<void>();
    unawaited(voice.pausedDuring(() => closed.future));
    showPopover(
      context,
      anchor: anchor,
      width: 320,
      padding: const EdgeInsets.all(EgeonSpace.s2),
      surface: PopoverSurface(
        color: c.carbon,
        border: c.lineStrong,
        shadow: EgeonShadow.drag,
      ),
      onClosed: closed.complete,
      builder: (_, close) => BlocProvider.value(
        value: words,
        child: _Fix(
          word,
          onKept: (spoken, before) {
            close();
            if (mounted) _kept(word, spoken, before);
          },
        ),
      ),
    );
  }

  void _kept(String word, String spoken, String? before) {
    final words = context.read<VoiceWordsCubit>();
    showToast(
      context,
      title: '"$word" agora soa "$spoken"',
      tone: ToastTone.success,
      actions: (close) => [
        IntrinsicWidth(
          child: Button(
            label: 'Desfazer',
            kind: ButtonKind.ghost,
            size: ButtonSize.sm,
            onPressed: () {
              close();
              if (words.isClosed) return;
              unawaited(
                before == null ? words.remove(word) : words.keep(word, before),
              );
            },
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _withdraw(),
    onPointerUp: (_) => _lifted(),
    child: SelectableRegion(
      key: _region,
      focusNode: widget.focusNode,
      selectionControls: emptyTextSelectionControls,
      onSelectionChanged: (content) => _changed(content?.plainText ?? ''),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (_) {
          _withdraw();
          return false;
        },
        child: widget.child,
      ),
    ),
  );
}

/// Centrado em cima da palavra; sem espaço, embaixo.
class _Above extends SingleChildLayoutDelegate {
  const _Above(this.anchor);

  final Rect anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size child) {
    const gap = EgeonSpace.s1;
    final x = (anchor.center.dx - child.width / 2).clamp(
      gap,
      (size.width - child.width - gap).clamp(gap, double.infinity),
    );
    final above = anchor.top - gap - child.height;
    return Offset(x, above < gap ? anchor.bottom + gap : above);
  }

  @override
  bool shouldRelayout(_Above old) => old.anchor != anchor;
}

class _Fix extends StatefulWidget {
  const _Fix(this.word, {required this.onKept});

  final String word;

  /// Guardou: como soa agora e como soava antes, se já estava no dicionário.
  final void Function(String spoken, String? before) onKept;

  @override
  State<_Fix> createState() => _FixState();
}

class _FixState extends State<_Fix> {
  late final String? _before = switch (context.read<VoiceWordsCubit>().state) {
    VoiceWordsShown(:final book) => book.words.named(widget.word)?.spoken,
    VoiceWordsHidden() => null,
  };
  late final _spoken = TextEditingController(text: _before);
  final _focus = FocusNode();

  @override
  void dispose() {
    _spoken.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _ready =>
      _spoken.text.trim().isNotEmpty && _spoken.text.trim() != _before;

  Future<void> _keep() async {
    if (!_ready) return;
    final spoken = _spoken.text.trim();
    final kept = await context.read<VoiceWordsCubit>().keep(
      widget.word,
      spoken,
    );
    if (kept && mounted) widget.onKept(spoken, _before);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final state = context.watch<VoiceWordsCubit>().state;
    if (state is! VoiceWordsShown) return const SizedBox.shrink();
    final trying = state.book.trying;
    Text text(String text, TextStyle style, Color color) => Text(
      text,
      style: style.copyWith(color: color, decoration: TextDecoration.none),
    );
    return Semantics(
      scopesRoute: true,
      explicitChildNodes: true,
      label: 'Corrigir pronúncia',
      child: ListenableBuilder(
        listenable: Listenable.merge([_spoken, _focus]),
        builder: (context, _) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: EgeonSpace.s1,
          children: [
            SizedBox(
              height: EgeonSize.controlMd,
              child: Row(
                children: [
                  VoiceListen(widget.word, trying: trying),
                  const SizedBox(width: EgeonSpace.s1 + 11),
                  Expanded(
                    child: Text(
                      widget.word,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: EgeonType.body.copyWith(
                        color: c.textPrimary,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Row(
              spacing: EgeonSpace.s1,
              children: [
                VoiceListen(_spoken.text, trying: trying),
                Expanded(
                  child: Container(
                    height: EgeonSize.controlMd,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: c.graphite,
                      borderRadius: BorderRadius.circular(EgeonRadius.md),
                      border: Border.all(
                        color: _focus.hasFocus ? c.accent : c.line,
                      ),
                    ),
                    child: VoiceInput(
                      controller: _spoken,
                      focusNode: _focus,
                      label: 'Como soa',
                      placeholder: 'Escreva como soa',
                      autofocus: true,
                      onSubmitted: _keep,
                    ),
                  ),
                ),
              ],
            ),
            if (state.problem case final problem?)
              text(problem, EgeonType.small, c.danger),
            Padding(
              padding: const EdgeInsets.only(left: 11, top: EgeonSpace.s1),
              child: Row(
                children: [
                  Expanded(
                    child: text(
                      'Vale para todos os agentes',
                      EgeonType.caption,
                      c.textSecondary,
                    ),
                  ),
                  Button(
                    label: 'Guardar',
                    kind: ButtonKind.primary,
                    size: ButtonSize.sm,
                    flat: true,
                    onPressed: _ready ? _keep : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
