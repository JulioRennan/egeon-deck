import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/editable.dart';
import '../../../../commons/widgets/eg/icon_data.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/square_button.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/voice_words.dart';
import '../cubit/voice_words_cubit.dart';

/// Diz o texto tal como está escrito: na palavra, é como a voz a lê sem
/// correção.
class VoiceListen extends StatelessWidget {
  const VoiceListen(this.text, {required this.trying, super.key});

  final String text;
  final VoiceTrying? trying;

  @override
  Widget build(BuildContext context) {
    final text = this.text.trim();
    final current = trying != null && trying!.spoken == text;
    if (current && !trying!.playing) {
      return const SizedBox.square(
        dimension: EgeonSize.controlSm,
        child: Center(child: Spinner()),
      );
    }
    return SquareButton(
      icon: EgIcons.play,
      tooltip: text.isEmpty ? 'Ouvir' : 'Ouvir "$text"',
      selected: current,
      size: EgeonSize.controlSm,
      onPressed: text.isEmpty
          ? null
          : () => context.read<VoiceWordsCubit>().listen(text),
    );
  }
}

/// Campo sem moldura própria: quem a desenha é a linha em volta.
class VoiceInput extends StatelessWidget {
  const VoiceInput({
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.onSubmitted,
    this.placeholder,
    this.autofocus = false,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final String? placeholder;
  final VoidCallback onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final style = EgeonType.body.copyWith(
      height: 20 / 14,
      color: c.textPrimary,
      decoration: TextDecoration.none,
    );
    return MouseRegion(
      cursor: SystemMouseCursors.text,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => focusNode.requestFocus(),
        child: Semantics(
          label: label,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              if (placeholder case final placeholder?)
                ListenableBuilder(
                  listenable: controller,
                  builder: (_, _) => controller.text.isEmpty
                      ? IgnorePointer(
                          child: Text(
                            placeholder,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: style.copyWith(
                              color: EgeonColors.placeholder,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              Editable(
                controller: controller,
                focusNode: focusNode,
                autofocus: autofocus,
                style: style,
                cursorColor: c.accent,
                selectionColor: c.termSelection,
                onSubmitted: (_) => onSubmitted(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
