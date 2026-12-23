import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../commons/widgets/eg/menu.dart';
import '../../../../commons/widgets/eg/popover.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_participant.dart';
import 'chat_face.dart';
import 'chat_header.dart';
import 'chat_palette.dart';
import 'chat_people.dart';

/// O que se faz com um agente pela ficha dele; nulo, a linha não aparece.
class AgentSheetActions {
  const AgentSheetActions({
    this.only,
    this.onOnly,
    this.onTerminal,
    this.onCanvas,
    this.onEdit,
  });

  /// O agente cuja conversa está sozinha na tela, se houver.
  final String? only;
  final ValueChanged<String?>? onOnly;
  final ValueChanged<String>? onTerminal;
  final VoidCallback? onCanvas;
  final ValueChanged<String>? onEdit;
}

/// A ficha do agente, embaixo do rosto dele no topo da conversa.
void showAgentSheet(
  BuildContext context, {
  required Rect anchor,
  required ChatParticipantInfo person,
  required AgentSheetActions actions,
}) {
  final id = person.id;
  final only = actions.only == id;
  showPopover(
    context,
    anchor: anchor,
    width: 304,
    padding: const EdgeInsets.all(6),
    // A camada nasce fora da conversa: o rosto precisa de quem está nela.
    builder: (context, close) => ChatPeople(
      participants: [person],
      child: Column(
        key: const ValueKey('agent-sheet'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Who(person: person),
          Menu(
            onSelected: close,
            items: [
              const MenuSeparator(),
              if (actions.onOnly case final show?)
                MenuItem(
                  only
                      ? 'Mostrar a conversa toda'
                      : 'Mostrar só a conversa com $id',
                  icon: EgIcons.message,
                  onSelected: () => show(only ? null : id),
                ),
              if (actions.onTerminal case final open?
                  when person.screen != null)
                MenuItem(
                  'Abrir o terminal',
                  icon: EgIcons.terminal,
                  onSelected: () => open(id),
                ),
              if (actions.onCanvas case final canvas?)
                MenuItem(
                  'Ver no canvas',
                  icon: EgIcons.canvas,
                  onSelected: canvas,
                ),
              if (actions.onEdit case final edit?)
                MenuItem(
                  'Papel e regras',
                  icon: EgIcons.edit,
                  onSelected: () => edit(id),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Who extends StatelessWidget {
  const _Who({required this.person});

  final ChatParticipantInfo person;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final small = EgeonType.small.copyWith(
      color: c.textSecondary,
      decoration: TextDecoration.none,
    );
    final about = person.description ?? person.role ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        EgeonSpace.s2,
        EgeonSpace.s3,
        EgeonSpace.s2,
        EgeonSpace.s1,
      ),
      child: Row(
        spacing: EgeonSpace.s3,
        children: [
          ChatFace(person.id, size: 64),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.id,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: EgeonType.label.copyWith(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: ChatPalette.ofId(context, person.id),
                    decoration: TextDecoration.none,
                  ),
                ),
                if (about.isNotEmpty)
                  Text(
                    about,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: small.copyWith(color: c.textPrimary),
                  ),
                Text(
                  ChatHeader.stateOf(person),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: small,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
