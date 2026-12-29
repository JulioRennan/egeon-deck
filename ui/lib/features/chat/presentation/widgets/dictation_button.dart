import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/attention_ring.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/live_dot.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../cubit/chat_dictation_cubit.dart';
import 'voice_button.dart';

/// O ditado no composer: o que mostrar, o gesto e o texto que chega.
class ComposerDictation {
  const ComposerDictation({
    required this.state,
    required this.onToggle,
    required this.pieces,
  });

  factory ComposerDictation.of(ChatDictationCubit cubit) => ComposerDictation(
    state: cubit.state,
    onToggle: cubit.toggle,
    pieces: cubit.pieces,
  );

  final ChatDictationState state;
  final VoidCallback onToggle;
  final Stream<String> pieces;

  bool get running => state is DictationRunning;
}

/// O microfone: um clique começa a ditar, outro para.
class DictationButton extends StatelessWidget {
  const DictationButton({
    required this.state,
    required this.onPressed,
    super.key,
  });

  final ChatDictationState state;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (state is DictationRecording)
        Positioned.fill(
          child: AttentionRing(
            color: context.eg.danger,
            radius: EgeonRadius.md,
            ring: false,
            child: const SizedBox.expand(),
          ),
        ),
      eg.IconButton(
        key: const ValueKey('composer-dictate'),
        icon: state is DictationRunning ? EgIcons.stop : EgIcons.mic,
        tooltip: switch (state) {
          DictationFinishing() => 'Transcrevendo…',
          DictationRunning() => 'Parar de ditar',
          _ => 'Ditar',
        },
        compact: true,
        onPressed: state is DictationFinishing ? null : onPressed,
      ),
    ],
  );
}

/// A linha acima do campo enquanto se dita, ou por que não deu.
class DictationStatusLine extends StatelessWidget {
  const DictationStatusLine({required this.state, super.key});

  final ChatDictationState state;

  static bool shows(ChatDictationState state) =>
      state is DictationRunning || state is DictationFailed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return switch (state) {
      DictationOpening() => const VoiceLine(
        mark: Spinner(size: EgeonSize.iconSm),
        text: 'Abrindo o microfone…',
      ),
      DictationRecording(notice: final notice?) => VoiceLine(
        mark: EgIcon(EgIcons.octagon, size: EgeonSize.iconSm, color: c.danger),
        text: notice,
        color: c.danger,
      ),
      DictationRecording(:final since) => VoiceLine(
        mark: LiveDot(color: c.danger),
        text: 'Ditando · o texto entra a cada pausa',
        tail: VoiceElapsed(key: ValueKey(since), since: since),
      ),
      DictationFinishing() => const VoiceLine(
        mark: Spinner(size: EgeonSize.iconSm),
        text: 'Transcrevendo…',
      ),
      DictationFailed(:final message) => VoiceLine(
        mark: EgIcon(EgIcons.octagon, size: EgeonSize.iconSm, color: c.danger),
        text: message,
        color: c.danger,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
