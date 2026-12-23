import 'package:egeon_deck/commons/utils/agent_identity.dart';
import 'package:egeon_deck/commons/widgets/eg/identity.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_block.dart';
import 'package:egeon_deck/features/chat/domain/entities/chat_participant.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_palette.dart';
import 'package:egeon_deck/features/chat/presentation/widgets/chat_people.dart';
import 'package:egeon_deck/theme/egeon_colors.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/eg_host.dart';

void main() {
  test('o mesmo id é sempre a mesma identidade', () {
    expect(agentIdentity('revisor'), agentIdentity('revisor'));
    expect(agentIdentity('maestro'), agentIdentity('maestro'));
  });

  test('os ids se espalham pelas 12 identidades', () {
    final seen = {
      for (final id in [
        'a',
        'b',
        'c',
        'revisor',
        'testes',
        'front',
        'back',
        'dev',
        'x1',
        'x2',
        'x3',
        'x4',
        'x5',
        'x6',
        'x7',
        'x8',
      ])
        agentIdentity(id),
    };
    expect(seen.length, greaterThan(5));
    expect(Identity.values.length, 12);
  });

  testWidgets('o chat e o card pintam o agente com a mesma cor', (
    tester,
  ) async {
    const c = EgeonColors.dark;
    const who = ChatWho(id: 'revisor', address: 'deck/revisor', isAgent: true);
    late BuildContext context;
    Future<void> mount({String? color}) => tester.pumpWidget(
      egHost(
        ChatPeople(
          participants: [
            ChatParticipantInfo(
              id: 'revisor',
              address: 'deck/revisor',
              isAgent: true,
              color: color,
            ),
          ],
          child: Builder(
            builder: (inner) {
              context = inner;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    await mount();
    expect(ChatPalette.of(context, who), agentIdentity('revisor').color(c));
    await mount(color: 'clay');
    expect(ChatPalette.ofId(context, 'revisor'), Identity.clay.color(c));
  });
}
