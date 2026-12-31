import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../commons/widgets/eg/button.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/pressable.dart';
import '../../../../commons/widgets/eg/round_button.dart';
import '../../../../commons/widgets/eg/tooltip.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/voice_conversation.dart';
import '../cubit/voice_cubit.dart';
import 'voice_orb.dart';

/// De quem é a vez, em palavras: quem não vê a esfera ouve isto.
String voiceStatus(VoiceConversation talk) => switch (talk.phase) {
  VoicePhase.loading => 'Abrindo o microfone…',
  VoicePhase.listening when talk.muted => 'Microfone desligado',
  VoicePhase.listening => 'Pode falar',
  VoicePhase.hearing => 'Ouvindo você…',
  VoicePhase.thinking => 'Trabalhando na resposta…',
  VoicePhase.speaking => 'Toque para interromper',
  VoicePhase.failed => 'A conversa parou',
};

/// Reconstrói com a conversa aberta; fechada, não ocupa nada.
class VoiceOpened extends StatelessWidget {
  const VoiceOpened({required this.builder, super.key});

  final Widget Function(VoiceConversation talk, VoiceCubit cubit) builder;

  @override
  Widget build(BuildContext context) => BlocBuilder<VoiceCubit, VoiceState>(
    builder: (context, state) => switch (state) {
      VoiceClosed() => const SizedBox.shrink(),
      VoiceOpen(:final conversation) => builder(
        conversation,
        context.read<VoiceCubit>(),
      ),
    },
  );
}

/// A esfera em cima da barra de mensagem. Só ela, a não ser quando há o que
/// dizer: preparando, no mudo, falando (o toque interrompe) ou com problema.
class VoiceStage extends StatelessWidget {
  const VoiceStage({this.captioned = false, super.key});

  /// Diz sempre de quem é a vez: fora do chat não há conversa à vista.
  final bool captioned;

  @override
  Widget build(BuildContext context) => VoiceOpened(
    builder: (talk, cubit) {
      final speaking = talk.phase == VoicePhase.speaking;
      final failed = talk.phase == VoicePhase.failed;
      final quiet = switch (talk.phase) {
        // Até a primeira fala, diz que já ouve: é o fim do preparo.
        VoicePhase.listening => !talk.muted && talk.heard != null,
        VoicePhase.hearing || VoicePhase.thinking => true,
        _ => false,
      };
      final caption =
          talk.notice ??
          (captioned || !quiet || MediaQuery.disableAnimationsOf(context)
              ? voiceStatus(talk)
              : null);
      final orb = Semantics(
        liveRegion: true,
        label: voiceStatus(talk),
        child: VoiceOrb(phase: talk.phase, muted: talk.muted),
      );
      return Column(
        key: const ValueKey('voice-stage'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (speaking)
            Tooltip(
              message: 'Interromper',
              child: Pressable(
                key: const ValueKey('voice-interrupt'),
                onPressed: cubit.interrupt,
                semanticLabel: 'Interromper',
                builder: (context, _) => orb,
              ),
            )
          else
            orb,
          if (caption != null)
            Padding(
              padding: const EdgeInsets.only(top: EgeonSpace.s1),
              child: _Caption(caption, alert: talk.notice != null),
            ),
          if (failed)
            Padding(
              padding: const EdgeInsets.only(top: EgeonSpace.s2),
              child: IntrinsicWidth(
                child: Button(
                  key: const ValueKey('voice-retry'),
                  size: ButtonSize.sm,
                  onPressed: () => cubit.restart(talk),
                  label: 'Tentar de novo',
                ),
              ),
            ),
          const SizedBox(height: EgeonSpace.s4),
        ],
      );
    },
  );
}

/// Com fundo próprio: a conversa passa por baixo.
class _Caption extends StatelessWidget {
  const _Caption(this.text, {required this.alert});

  final String text;
  final bool alert;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      key: const ValueKey('voice-caption'),
      constraints: const BoxConstraints(maxWidth: 480),
      padding: const EdgeInsets.symmetric(
        horizontal: EgeonSpace.s3,
        vertical: EgeonSpace.s1,
      ),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.lg),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: EgeonType.small.copyWith(
          color: alert ? c.attention : c.textSecondary,
          decoration: TextDecoration.none,
        ),
      ),
    );
  }
}

class VoiceMuteButton extends StatelessWidget {
  const VoiceMuteButton({super.key});

  @override
  Widget build(BuildContext context) => VoiceOpened(
    builder: (talk, cubit) => RoundButton(
      key: const ValueKey('voice-mute'),
      icon: talk.muted ? EgIcons.micOff : EgIcons.mic,
      tooltip: talk.muted ? 'Ligar o microfone' : 'Desligar o microfone',
      onPressed: talk.phase == VoicePhase.failed
          ? null
          : () => cubit.setMuted(on: !talk.muted),
    ),
  );
}

class VoiceCloseButton extends StatelessWidget {
  const VoiceCloseButton({super.key});

  @override
  Widget build(BuildContext context) => RoundButton(
    key: const ValueKey('voice-close'),
    icon: EgIcons.x,
    tooltip: 'Encerrar a conversa por voz',
    filled: true,
    onPressed: context.read<VoiceCubit>().stop,
  );
}

/// As opções da conversa: as vozes, com a em uso marcada, e a pronúncia.
List<MenuItem> voiceMenu(VoiceCubit cubit, {required VoidCallback onWords}) =>
    switch (cubit.state) {
      VoiceClosed() => const [],
      VoiceOpen(:final conversation) => [
        for (final option in conversation.options)
          MenuItem(
            'Voz ${option.label.toLowerCase()}',
            selected: option.value == conversation.voice,
            onSelected: () => cubit.chooseVoice(option.value),
          ),
        MenuItem('Corrigir pronúncia…', onSelected: onWords),
      ],
    };
