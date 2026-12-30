import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/icon_data.dart';
import '../../../../commons/widgets/eg/segmented_control.dart';
import '../../../../commons/widgets/eg/square_button.dart';
import '../../../../commons/widgets/eg/toggle.dart';
import '../../../../commons/widgets/settings_row.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/voice_words.dart';
import '../cubit/voice_words_cubit.dart';
import 'voice_word_fields.dart';

/// Como na folha "Egeon — Pronúncia da voz" do Claude Design (opção C): o
/// campo de cima busca e adiciona, a lista rola no meio, e a chave dos agentes
/// fica no pé.
class VoiceWordsPanel extends StatefulWidget {
  const VoiceWordsPanel({super.key});

  @override
  State<VoiceWordsPanel> createState() => _VoiceWordsPanelState();
}

class _VoiceWordsPanelState extends State<VoiceWordsPanel> {
  /// A palavra do campo de cima, que também filtra a lista.
  final _word = TextEditingController();

  @override
  void dispose() {
    _word.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<VoiceWordsCubit>();
    final state = cubit.state;
    if (state is! VoiceWordsShown) return const SizedBox.shrink();
    final book = state.book;
    final problem = state.problem;
    final c = context.eg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            EgeonSpace.s6,
            EgeonSpace.s1,
            EgeonSpace.s6,
            EgeonSpace.s4,
          ),
          child: _Text(
            'Escreva como a palavra soa. Vale só na fala; no chat, o texto não '
            'muda.',
            color: c.textSecondary,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s6),
          child: _NewWord(_word, words: book.words, trying: book.trying),
        ),
        if (problem case final problem?)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              EgeonSpace.s6,
              EgeonSpace.s2,
              EgeonSpace.s6,
              0,
            ),
            child: _Text(problem, color: c.danger),
          ),
        Container(
          margin: const EdgeInsets.fromLTRB(
            EgeonSpace.s6,
            EgeonSpace.s3,
            EgeonSpace.s6,
            0,
          ),
          padding: const EdgeInsets.only(
            left: _inset + EgeonSize.controlSm + _gap,
            bottom: 6,
          ),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: c.lineSubtle)),
          ),
          child: Row(
            spacing: _gap,
            children: [
              const SizedBox(width: _wordColumn, child: _Head('Palavra')),
              const SizedBox(width: EgeonSize.controlSm),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.only(left: _fieldInset),
                  child: _Head('Como soa'),
                ),
              ),
              const _Head('Ouvir com'),
              const SizedBox(width: _gap),
              SegmentedControl(
                label: 'Ouvir com',
                size: SegmentedSize.sm,
                options: [
                  for (final o in book.options) SegmentOption(o.value, o.label),
                ],
                value: state.voice,
                onChanged: cubit.chooseVoice,
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: EgeonSpace.s6,
              vertical: EgeonSpace.s1,
            ),
            child: ListenableBuilder(
              listenable: _word,
              builder: (context, _) {
                final look = _word.text.trim().toLowerCase();
                final found = [
                  for (final w in book.words)
                    if (w.word.toLowerCase().contains(look)) w,
                ];
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final word in found)
                      _WordRow(
                        word,
                        trying: book.trying,
                        key: ValueKey(word.word),
                      ),
                    if (found.isEmpty && look.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(EgeonSpace.s3),
                        child: _Text(
                          'Ainda não está na lista. Escreva como soa para '
                          'adicionar.',
                          color: c.textSecondary,
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: EgeonSpace.s6),
          child: SettingsRow(
            'Agentes podem corrigir',
            about: 'Peça a um agente, no chat ou por voz, e ele muda a lista.',
            control: Semantics(
              label: 'Agentes podem corrigir',
              child: Toggle(
                on: book.agents,
                onChanged: (on) => cubit.allowAgents(on: on),
                large: true,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// As colunas são as mesmas na palavra nova, no cabeçalho e na lista.
const _inset = EgeonSpace.s1;
const _gap = EgeonSpace.s1;
const _wordColumn = 164.0;
const _fieldInset = 11.0;

class _Text extends StatelessWidget {
  const _Text(this.text, {required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: EgeonType.small.copyWith(
      color: color,
      decoration: TextDecoration.none,
    ),
  );
}

class _Head extends StatelessWidget {
  const _Head(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: EgeonType.caption.copyWith(
      color: context.eg.textSecondary,
      decoration: TextDecoration.none,
    ),
  );
}

class _NewWord extends StatefulWidget {
  const _NewWord(this.word, {required this.words, required this.trying});

  final TextEditingController word;
  final List<VoiceWord> words;
  final VoiceTrying? trying;

  @override
  State<_NewWord> createState() => _NewWordState();
}

class _NewWordState extends State<_NewWord> {
  final _spoken = TextEditingController();
  final _wordFocus = FocusNode();
  final _spokenFocus = FocusNode();

  @override
  void dispose() {
    _spoken.dispose();
    _wordFocus.dispose();
    _spokenFocus.dispose();
    super.dispose();
  }

  TextEditingController get _word => widget.word;

  /// A já guardada com este nome: em vez de adicionar, corrige.
  VoiceWord? get _saved => widget.words.named(_word.text);

  bool get _ready =>
      _word.text.trim().isNotEmpty && _spoken.text.trim().isNotEmpty;

  Future<void> _add() async {
    if (!_ready) return;
    final added = await context.read<VoiceWordsCubit>().keep(
      _word.text,
      _spoken.text,
    );
    if (!added || !mounted) return;
    _word.clear();
    _spoken.clear();
    _wordFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_word, _spoken, _wordFocus, _spokenFocus]),
    builder: (context, _) {
      final c = context.eg;
      final focused = _wordFocus.hasFocus || _spokenFocus.hasFocus;
      return Container(
        height: 46,
        padding: const EdgeInsets.only(left: _inset - 1, right: 7),
        decoration: BoxDecoration(
          color: c.carbon,
          borderRadius: BorderRadius.circular(EgeonRadius.corner),
          border: Border.all(color: focused ? c.accent : c.line),
        ),
        child: Row(
          spacing: _gap,
          children: [
            VoiceListen(_word.text, trying: widget.trying),
            SizedBox(
              width: _wordColumn,
              child: VoiceInput(
                controller: _word,
                focusNode: _wordFocus,
                label: 'Palavra',
                placeholder: 'Buscar ou adicionar',
                onSubmitted: _add,
              ),
            ),
            // O fio fica na borda do ▶, sem ocupar coluna: o texto alinha com
            // o da lista.
            DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border(left: BorderSide(color: c.line)),
              ),
              child: VoiceListen(_spoken.text, trying: widget.trying),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: _fieldInset),
                child: VoiceInput(
                  controller: _spoken,
                  focusNode: _spokenFocus,
                  label: 'Como soa',
                  placeholder: 'Como soa',
                  onSubmitted: _add,
                ),
              ),
            ),
            Button(
              label: _saved == null ? 'Adicionar' : 'Corrigir',
              kind: ButtonKind.primary,
              size: ButtonSize.sm,
              flat: true,
              onPressed: _ready ? _add : null,
            ),
          ],
        ),
      );
    },
  );
}

class _WordRow extends StatefulWidget {
  const _WordRow(this.word, {required this.trying, super.key});

  final VoiceWord word;
  final VoiceTrying? trying;

  @override
  State<_WordRow> createState() => _WordRowState();
}

class _WordRowState extends State<_WordRow> {
  late final _spoken = TextEditingController(text: widget.word.spoken);
  late final _focus = FocusNode()..addListener(_left);
  bool _hovered = false;
  bool _within = false;

  @override
  void didUpdateWidget(_WordRow old) {
    super.didUpdateWidget(old);
    if (old.word.spoken != widget.word.spoken && !_focus.hasFocus) {
      _spoken.text = widget.word.spoken;
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _spoken.dispose();
    super.dispose();
  }

  void _left() {
    if (!_focus.hasFocus) _save();
  }

  Future<void> _save() async {
    final spoken = _spoken.text.trim();
    if (spoken == widget.word.spoken) return;
    // Vazio não é correção: volta ao que valia.
    final kept =
        spoken.isNotEmpty &&
        await context.read<VoiceWordsCubit>().keep(widget.word.word, spoken);
    if (!kept && mounted) _spoken.text = widget.word.spoken;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final word = widget.word.word;
    final active = _hovered || _within;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (within) => setState(() => _within = within),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Container(
          height: 38,
          padding: const EdgeInsets.only(left: _inset, right: EgeonSpace.s1),
          decoration: BoxDecoration(
            color: _hovered ? c.carbon : null,
            borderRadius: BorderRadius.circular(EgeonRadius.md),
          ),
          child: Row(
            spacing: _gap,
            children: [
              VoiceListen(word, trying: widget.trying),
              SizedBox(
                width: _wordColumn,
                child: Text(
                  word,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.body.copyWith(
                    height: 20 / 14,
                    color: c.textPrimary,
                    decoration: TextDecoration.none,
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: _spoken,
                builder: (_, _) =>
                    VoiceListen(_spoken.text, trying: widget.trying),
              ),
              Expanded(
                child: ListenableBuilder(
                  listenable: _focus,
                  builder: (context, child) => Container(
                    height: EgeonSize.controlSm,
                    padding: const EdgeInsets.symmetric(
                      horizontal: _fieldInset - 1,
                    ),
                    decoration: BoxDecoration(
                      color: active ? c.graphite : null,
                      borderRadius: BorderRadius.circular(EgeonRadius.sm),
                      border: Border.all(
                        color: _focus.hasFocus
                            ? c.accent
                            : active
                            ? c.line
                            : EgeonColors.clear,
                      ),
                    ),
                    child: child,
                  ),
                  child: VoiceInput(
                    controller: _spoken,
                    focusNode: _focus,
                    label: 'Como soa $word',
                    onSubmitted: _save,
                  ),
                ),
              ),
              Opacity(
                opacity: active ? 1 : EgeonOpacity.hoverReveal,
                alwaysIncludeSemantics: true,
                child: SquareButton(
                  icon: EgIcons.trash,
                  tooltip: 'Remover $word',
                  size: EgeonSize.controlSm,
                  onPressed: () => context.read<VoiceWordsCubit>().remove(word),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
