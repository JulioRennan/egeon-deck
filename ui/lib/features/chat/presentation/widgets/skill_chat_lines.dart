import 'package:flutter/widgets.dart';

import '../../../../commons/utils/agent_identity.dart';
import '../../../../commons/widgets/eg/eg_icon.dart';
import '../../../../theme/egeon_colors.dart';
import '../../../../theme/egeon_tokens.dart';
import '../../../../theme/egeon_type.dart';
import '../../domain/entities/chat_block.dart';

/// O passo "Usou a skill X" na resposta do agente: a pastinha em accent e o
/// nome em mono.
class SkillUseLine extends StatelessWidget {
  const SkillUseLine({required this.block, super.key});

  final SkillUseBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    return Padding(
      key: ValueKey('chat-skill-use-${block.id}'),
      padding: const EdgeInsets.only(left: EgeonSpace.s3 + 2),
      child: Row(
        spacing: EgeonSpace.s2,
        children: [
          EgIcon(EgIcons.skill, size: EgeonSize.iconSm, color: c.accent),
          Flexible(
            child: Text.rich(
              TextSpan(
                style: EgeonType.small.copyWith(color: c.textSecondary),
                children: [
                  const TextSpan(text: 'Usou a skill '),
                  TextSpan(
                    text: block.name,
                    style: EgeonType.monoMeta.copyWith(color: c.textPrimary),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A mudança de skills na conversa: uma linha discreta entre dois fios, com o
/// texto do core; as skills em mono e o agente na cor dele.
class SkillsNoteLine extends StatelessWidget {
  const SkillsNoteLine({required this.block, super.key});

  final SkillsNoteBlock block;

  @override
  Widget build(BuildContext context) {
    final c = context.eg;
    final base = EgeonType.caption.copyWith(
      color: c.textSecondary,
      fontWeight: FontWeight.w400,
    );
    final rule = Expanded(
      child: SizedBox(
        height: EgeonBorder.hairline,
        child: ColoredBox(color: c.lineSubtle),
      ),
    );
    return Padding(
      key: ValueKey('chat-skills-note-${block.id}'),
      padding: const EdgeInsets.symmetric(vertical: EgeonSpace.s2),
      child: Row(
        spacing: EgeonSpace.s3 - 2,
        children: [
          rule,
          Flexible(
            flex: 4,
            child: Text.rich(
              TextSpan(style: base, children: _spans(c)),
              textAlign: TextAlign.center,
            ),
          ),
          rule,
        ],
      ),
    );
  }

  /// O texto vem pronto; só se pinta o que ele cita.
  List<TextSpan> _spans(EgeonColors c) {
    final node = block.node;
    final styles = <String, TextStyle>{
      for (final s in block.skills)
        s: EgeonType.monoMeta.copyWith(color: c.textPrimary),
    };
    if (node != null) {
      styles[node] = TextStyle(color: agentIdentity(node).color(c));
    }
    if (styles.isEmpty) return [TextSpan(text: block.text)];
    final names = styles.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final pattern = RegExp(
      '(?<![\\w-])(${names.map(RegExp.escape).join('|')})(?![\\w-])',
    );
    final spans = <TextSpan>[];
    var at = 0;
    for (final m in pattern.allMatches(block.text)) {
      if (m.start > at) {
        spans.add(TextSpan(text: block.text.substring(at, m.start)));
      }
      spans.add(TextSpan(text: m[0], style: styles[m[0]]));
      at = m.end;
    }
    if (at < block.text.length) {
      spans.add(TextSpan(text: block.text.substring(at)));
    }
    return spans;
  }
}
