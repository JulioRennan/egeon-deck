import 'package:egeon_client/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_ds/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';

import '../../../../commons/widgets/people.dart';
import '../../../../commons/widgets/screen.dart';

/// Quem está na conversa, para as linhas saberem o nome, a cor e o rosto de um
/// id.
class People extends InheritedWidget {
  const People({required this.agents, required super.child, super.key});

  final List<ChatParticipantInfo> agents;

  static ChatParticipantInfo? of(BuildContext context, String id) {
    final people = context.dependOnInheritedWidgetOfExactType<People>();
    for (final agent in people?.agents ?? const <ChatParticipantInfo>[]) {
      if (agent.id == id) return agent;
    }
    return null;
  }

  static Persona persona(BuildContext context, String id) =>
      switch (of(context, id)) {
        null => Persona(id),
        final agent => Persona.of(agent),
      };

  static String nameOf(BuildContext context, String id) =>
      of(context, id)?.title ?? id;

  static Color colorOf(BuildContext context, String id) =>
      persona(context, id).tint(context.eg);

  /// O nome na cor dele, no meio de um texto.
  static TextSpan name(BuildContext context, String id) =>
      named(nameOf(context, id), colorOf(context, id));

  /// O texto comum com o nome de cada agente na cor dele. Só a palavra inteira
  /// conta.
  static List<InlineSpan> paint(
    BuildContext context,
    String text,
    TextStyle base,
  ) {
    final people = context.dependOnInheritedWidgetOfExactType<People>();
    final names = {
      for (final a in people?.agents ?? const <ChatParticipantInfo>[]) ...{
        a.id: a.id,
        a.title: a.id,
      },
    };
    if (names.isEmpty) return [TextSpan(text: text, style: base)];
    final words = names.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    final pattern = RegExp(
      '(?<![\\w-])(${words.map(RegExp.escape).join('|')})(?![\\w-])',
    );
    final out = <InlineSpan>[];
    var at = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > at) {
        out.add(TextSpan(text: text.substring(at, m.start), style: base));
      }
      out.add(
        TextSpan(
          text: m[0],
          style: base.copyWith(
            color: colorOf(context, names[m[0]]!),
            fontWeight: FontWeight.w600,
          ),
        ),
      );
      at = m.end;
    }
    out.add(TextSpan(text: text.substring(at), style: base));
    return out;
  }

  @override
  bool updateShouldNotify(People old) {
    if (old.agents.length != agents.length) return true;
    for (final (i, agent) in agents.indexed) {
      final before = old.agents[i];
      if (!agent.sameFace(before) || agent.activity != before.activity) {
        return true;
      }
    }
    return false;
  }
}
