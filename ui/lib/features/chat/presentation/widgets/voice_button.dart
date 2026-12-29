import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/attention_ring.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/live_dot.dart';
import '../../../../commons/widgets/eg/spinner.dart';
import '../../../../commons/widgets/eg/toast.dart';
import '../../../../commons/widgets/eg/workbench_clock.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../cubit/chat_composer_cubit.dart';
import '../cubit/chat_voice_cubit.dart';

/// O que o botão mostra para o destino do composer. Apertado, é o de quem foi
/// apertado, mesmo que o destino mude.
ComposerVoice composerVoice(ChatComposerState composer, ChatVoiceState voice) {
  if (voice case VoiceHandHolding(:final agent)) return voice.of(agent);
  if (composer case ComposerToAll(:final agents)) {
    return agents.any((a) => a.voice)
        ? const VoiceUnaddressed()
        : const VoiceHidden();
  }
  final target = composer.target;
  if (target == null || !target.voice) return const VoiceHidden();
  return voice.of(target.id);
}

/// Quanto fica o aviso de que o modo de voz foi ligado: ligar dura menos do
/// que se leva para lê-lo, por isso ele não mora na linha de estado.
const _noticeTime = Duration(seconds: 10);

/// O microfone ao lado do enviar: grava enquanto está apertado. Gravando, o
/// pulso em `danger` o contorna.
class VoiceButton extends StatefulWidget {
  const VoiceButton({
    required this.state,
    required this.onHold,
    required this.onRelease,
    this.blocked,
    super.key,
  });

  final ComposerVoice state;

  /// Apertado: o agente em quem se fala.
  final ValueChanged<String> onHold;
  final VoidCallback onRelease;

  /// Por que não dá para falar agora, quando o motivo é do composer.
  final String? blocked;

  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Com a janela sem o foco (⌘Tab, um diálogo do sistema) o soltar do
    // ponteiro pode nunca chegar, e o CLI ficaria gravando.
    _lifecycle = AppLifecycleListener(onInactive: () => widget.onRelease());
    _warn(null);
  }

  @override
  void didUpdateWidget(VoiceButton old) {
    super.didUpdateWidget(old);
    _warn(old.state);
  }

  void _warn(ComposerVoice? before) {
    final now = widget.state;
    if (now is! VoicePreparing || now.notice.isEmpty) return;
    if (before is VoicePreparing && before.notice == now.notice) return;
    // O aviso entra no overlay, que não se mexe no meio de um build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showToast(
        context,
        title: 'Ligando a voz do CLI',
        description: now.notice,
        duration: _noticeTime,
      );
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final blocked = widget.blocked;
    final recording = state is VoiceRecording;
    final (hint, enabled) = switch (state) {
      VoiceRecording() => ('Solte para enviar', true),
      VoicePreparing() => ('Segure até aparecer "Gravando"', true),
      VoiceUnaddressed() => ('Escolha um agente em "Para" para falar', false),
      VoiceTranscribing() => ('Transcrevendo…', false),
      _ when blocked != null => (blocked, false),
      _ => ('Segure para falar', true),
    };
    // O botão é o do DS; quem sabe de apertar e soltar é o ponteiro em volta,
    // que ouve o soltar mesmo fora dele.
    return Listener(
      key: const ValueKey('composer-mic'),
      onPointerDown: (event) {
        if (enabled && event.buttons == kPrimaryButton) {
          if (state case VoiceOfAgent(:final agent)) widget.onHold(agent);
        }
      },
      onPointerUp: (_) => widget.onRelease(),
      onPointerCancel: (_) => widget.onRelease(),
      child: Stack(
        children: [
          if (recording)
            Positioned.fill(
              key: const ValueKey('voice-pulse'),
              child: AttentionRing(
                color: context.eg.danger,
                radius: EgeonRadius.md,
                ring: false,
                child: const SizedBox.expand(),
              ),
            ),
          // Fora do foco: pelo teclado ele pareceria acionável sem gravar.
          ExcludeFocus(
            key: const ValueKey('voice-icon'),
            child: eg.IconButton(
              icon: EgIcons.mic,
              tooltip: hint,
              compact: true,
              onPressed: enabled ? () {} : null,
            ),
          ),
        ],
      ),
    );
  }
}

/// A linha acima do campo enquanto a voz acontece: preparando, gravando (com o
/// tempo), transcrevendo, o recado ou o erro.
class VoiceStatusLine extends StatelessWidget {
  const VoiceStatusLine({required this.state, super.key});

  final ComposerVoice state;

  static bool shows(ComposerVoice state) =>
      state is VoicePreparing ||
      state is VoiceRecording ||
      state is VoiceTranscribing ||
      state is VoiceHint ||
      state is VoiceFailed;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    Widget line(Widget mark, String text, {Color? color, Widget? tail}) =>
        VoiceLine(
          key: const ValueKey('voice-status'),
          mark: mark,
          text: text,
          color: color,
          tail: tail,
        );
    return switch (state) {
      VoicePreparing(:final enabling) => line(
        const Spinner(size: EgeonSize.iconSm),
        enabling ? 'Ligando a voz do CLI… segure' : 'Preparando… segure',
      ),
      VoiceRecording(:final agent, :final since) => line(
        LiveDot(color: c.danger),
        'Gravando para $agent · solte para enviar',
        tail: VoiceElapsed(key: ValueKey(since), since: since),
      ),
      VoiceTranscribing() => line(
        const Spinner(size: EgeonSize.iconSm),
        'Transcrevendo…',
      ),
      VoiceHint(:final message) => line(
        EgIcon(EgIcons.info, size: EgeonSize.iconSm, color: c.textMuted),
        message,
      ),
      VoiceFailed(:final message) => line(
        EgIcon(EgIcons.octagon, size: EgeonSize.iconSm, color: c.danger),
        message.isEmpty ? 'A voz falhou' : message,
        color: c.danger,
      ),
      _ => const SizedBox.shrink(),
    };
  }
}

/// Uma linha de estado da voz: a marca, o texto e o que vai no fim.
class VoiceLine extends StatelessWidget {
  const VoiceLine({
    required this.mark,
    required this.text,
    this.color,
    this.tail,
    super.key,
  });

  final Widget mark;
  final String text;
  final Color? color;
  final Widget? tail;

  @override
  Widget build(BuildContext context) => Row(
    spacing: EgeonSpace.s2,
    children: [
      mark,
      Flexible(
        child: Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: EgeonType.small.copyWith(
            color: color ?? context.eg.textSecondary,
            decoration: TextDecoration.none,
          ),
        ),
      ),
      ?tail,
    ],
  );
}

/// O tempo da gravação, `mm:ss`, andando de segundo em segundo.
class VoiceElapsed extends StatefulWidget {
  const VoiceElapsed({required this.since, super.key});

  final DateTime since;

  @override
  State<VoiceElapsed> createState() => _VoiceElapsedState();
}

class _VoiceElapsedState extends State<VoiceElapsed> {
  late final Duration _start;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    final gone = DateTime.now().difference(widget.since);
    _start = gone.isNegative ? Duration.zero : gone;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text(
    WorkbenchClock.format(_start + Duration(seconds: _timer.tick)),
    key: const ValueKey('voice-time'),
    style: EgeonType.monoMeta.copyWith(
      color: context.eg.textPrimary,
      decoration: TextDecoration.none,
    ),
  );
}
