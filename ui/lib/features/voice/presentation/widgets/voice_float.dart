import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/icon_button.dart' as eg;
import '../../../../commons/widgets/eg/layer.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../commons/widgets/shell_layers.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/voice_conversation.dart';
import 'voice_stage.dart';

/// O modo voz quando o chat da conversa não está à vista (o canvas, outra
/// bancada): o microfone está aberto, então a esfera segue na tela, com quem se
/// fala e como sair. No chat quem a mostra é a barra de mensagem.
class VoiceFloat extends StatelessWidget {
  const VoiceFloat({required this.hidden, required this.onWords, super.key});

  /// O chat desta conversa já a mostra.
  final bool Function(VoiceConversation talk) hidden;

  /// Abrir o dicionário de pronúncia.
  final VoidCallback onWords;

  @override
  Widget build(BuildContext context) => VoiceOpened(
    builder: (talk, cubit) => hidden(talk)
        ? const SizedBox.shrink()
        : Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.all(ShellLayers.bottomMargin),
              child: Column(
                key: const ValueKey('voice-float'),
                mainAxisSize: MainAxisSize.min,
                children: [
                  const VoiceStage(captioned: true),
                  _Bar(
                    who: '${talk.nodeId} · ${talk.bench}',
                    menu: () => voiceMenu(cubit, onWords: onWords),
                  ),
                ],
              ),
            ),
          ),
  );
}

class _Bar extends StatelessWidget {
  const _Bar({required this.who, required this.menu});

  final String who;
  final List<MenuItem> Function() menu;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.fromLTRB(EgeonSpace.s4, 8, 8, 8),
      decoration: BoxDecoration(
        color: c.carbon,
        borderRadius: BorderRadius.circular(EgeonRadius.full),
        border: Border.all(color: c.lineStrong),
        boxShadow: EgeonShadow.drag,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: EgeonSpace.s2,
        children: [
          Flexible(
            child: Text(
              who,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: EgeonType.body.copyWith(
                color: c.textPrimary,
                decoration: TextDecoration.none,
              ),
            ),
          ),
          Builder(
            builder: (context) => eg.IconButton(
              key: const ValueKey('voice-menu'),
              icon: EgIcons.more,
              tooltip: 'Opções da voz',
              compact: true,
              onPressed: () => showMenu(
                context,
                anchor: globalRectOf(context),
                placement: PopoverPlacement.bottomEnd,
                width: 200,
                look: MenuLook.card,
                items: menu(),
              ),
            ),
          ),
          const VoiceMuteButton(),
          const VoiceCloseButton(),
        ],
      ),
    );
  }
}
