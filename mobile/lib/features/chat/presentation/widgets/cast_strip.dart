import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_ds/commons/widgets/eg/pressable.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:egeon_ds/theme/egeon_tokens.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/touch_type.dart';
import '../../../../commons/widgets/people.dart';

/// Os personagens da bancada, em fila: tocar num deles passa a escrever a ele;
/// em quem já está escolhido, abre a ficha.
class CastStrip extends StatelessWidget {
  const CastStrip({
    required this.agents,
    required this.to,
    required this.onEveryone,
    required this.onAgent,
    required this.onSheet,
    super.key,
  });

  final List<ChatParticipantInfo> agents;

  /// O escolhido; nulo é todos.
  final String? to;
  final VoidCallback onEveryone;
  final ValueChanged<ChatParticipantInfo> onAgent;
  final ValueChanged<ChatParticipantInfo> onSheet;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 60,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      itemCount: agents.length + (agents.length > 1 ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(width: 2),
      itemBuilder: (context, i) {
        final c = context.eg;
        if (agents.length > 1 && i == 0) {
          return _slot(
            context,
            key: 'everyone',
            label: 'Todos',
            selected: to == null,
            onPressed: onEveryone,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Todos',
                style: TouchType.label.copyWith(
                  color: to == null ? c.textPrimary : c.textSecondary,
                ),
              ),
            ),
          );
        }
        final agent = agents[agents.length > 1 ? i - 1 : i];
        final on = agent.id == to;
        return _slot(
          context,
          key: agent.id,
          label: '${agent.title}. ${agent.status}',
          selected: on,
          onPressed: () => on ? onSheet(agent) : onAgent(agent),
          child: SizedBox(
            width: 58,
            child: Center(
              child: RoundFace(
                Persona.of(agent),
                size: 46,
                activity: agent.activity,
                crown: agent.maestro,
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _slot(
    BuildContext context, {
    required String key,
    required String label,
    required bool selected,
    required VoidCallback onPressed,
    required Widget child,
  }) {
    final c = context.eg;
    return Semantics(
      selected: selected,
      child: Pressable(
        key: ValueKey('to-$key'),
        semanticLabel: label,
        onPressed: onPressed,
        builder: (context, s) => Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? c.accentSoft
                : s.pressed
                ? c.steel
                : EgeonColors.clear,
            borderRadius: BorderRadius.circular(EgeonRadius.lg),
            border: Border.all(
              color: selected
                  ? c.accent.withValues(alpha: 0.35)
                  : EgeonColors.clear,
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}
