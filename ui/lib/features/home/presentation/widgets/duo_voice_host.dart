import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/adapters/injector.dart';
import '../../../chat/presentation/cubit/chat_dictation_cubit.dart';
import '../../../chat/presentation/widgets/dictation_button.dart';
import '../../../duo/presentation/widgets/duo_voice.dart';
import '../../../voice/domain/entities/voice_conversation.dart';
import '../../../voice/presentation/cubit/voice_cubit.dart';
import '../../../voice/presentation/widgets/voice_stage.dart';
import 'settings_dialog.dart';

/// Junta à conversa com o Duo o ditado do chat e o modo voz, com as mesmas
/// peças de lá.
class DuoVoiceHost extends StatefulWidget {
  const DuoVoiceHost({
    required this.duo,
    required this.shown,
    required this.builder,
    super.key,
  });

  final String duo;

  /// O Duo cuja conversa está à vista. Quem sabe é ela mesma: na janela
  /// estreita as tarefas ficam no lugar dela, com a tela do Duo aberta.
  final ValueNotifier<String?> shown;
  final Widget Function(DuoVoice voice) builder;

  @override
  State<DuoVoiceHost> createState() => _DuoVoiceHostState();
}

class _DuoVoiceHostState extends State<DuoVoiceHost> {
  String get duo => widget.duo;

  // Depois do quadro: quem ouve se refaz, e aqui a árvore ainda está em obras.
  @override
  void initState() {
    super.initState();
    final shown = widget.shown;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) shown.value = duo;
    });
  }

  @override
  void dispose() {
    final (shown, gone) = (widget.shown, duo);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (shown.value == gone) shown.value = null;
    });
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => inject<ChatDictationCubit>(),
    child: BlocSelector<VoiceCubit, VoiceState, bool>(
      selector: (state) => switch (state) {
        VoiceOpen(
          conversation: VoiceConversation(partner: VoiceWithDuo(:final id)),
        ) =>
          id == duo,
        _ => false,
      },
      builder: (context, talking) =>
          BlocBuilder<ChatDictationCubit, ChatDictationState>(
            builder: (context, state) => widget.builder(
              DuoVoice(
                talk: talking ? _talk(context) : null,
                // O ditado e a conversa são a mesma instalação de voz.
                onTalk: state is DictationHidden
                    ? null
                    : () => context.read<VoiceCubit>().startDuo(duo),
                dictation: _dictation(context, state),
              ),
            ),
          ),
    ),
  );

  DuoTalking _talk(BuildContext context) => DuoTalking(
    stage: const VoiceStage(),
    controls: const [VoiceMuteButton(), VoiceCloseButton()],
    menu: () => voiceMenu(
      context.read<VoiceCubit>(),
      onWords: () => const VoiceWordsRequested().dispatch(context),
    ),
  );

  DuoDictation? _dictation(BuildContext context, ChatDictationState state) {
    if (state is DictationHidden) return null;
    final cubit = context.read<ChatDictationCubit>();
    return DuoDictation(
      phase: switch (state) {
        DictationFinishing() => DuoDictationPhase.finishing,
        DictationRunning() => DuoDictationPhase.running,
        DictationFailed() => DuoDictationPhase.failed,
        _ => DuoDictationPhase.ready,
      },
      pieces: cubit.pieces,
      onToggle: cubit.toggle,
      button: (onPressed) =>
          DictationButton(state: state, onPressed: onPressed),
      status: DictationStatusLine.shows(state)
          ? DictationStatusLine(state: state)
          : null,
    );
  }
}
