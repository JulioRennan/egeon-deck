import 'dart:io';

import 'package:egeon_deck/commons/utils/agent_avatar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('todo retrato da lista tem o PNG, e todo PNG está na lista', () {
    final files = {
      for (final f in Directory(
        '../packages/egeon_ds/assets/avatars',
      ).listSync())
        f.uri.pathSegments.last.replaceFirst('.png', ''),
    };
    expect(files, agentAvatars.keys.toSet());
    expect(files, hasLength(56));
  });

  test('sem escolha, o retrato sai do id e não muda', () {
    expect(agentAvatar('claude'), agentAvatar('claude'));
    // Fixado: mudar a conta ou a ordem trocaria o retrato de todo mundo.
    expect(agentAvatar('a'), agentAvatars.keys.elementAt(97 % 56));
  });

  test('o escolhido vence; o que este app não conhece cai no do id', () {
    expect(agentAvatar('claude', chosen: 'golem'), 'golem');
    expect(agentAvatar('claude', chosen: 'nao-existe'), agentAvatar('claude'));
  });

  test('os grupos trazem cada retrato uma vez', () {
    final grouped = agentAvatarGroups.values.expand((g) => g).toList();
    expect(grouped.toSet(), agentAvatars.keys.toSet());
    expect(grouped, hasLength(agentAvatars.length));
  });
}
