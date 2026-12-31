import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:egeon_mobile/core/adapters/noise.dart';
import 'package:egeon_mobile/core/adapters/relay_proof.dart';
import 'package:flutter_test/flutter_test.dart';

/// Os bytes que o core gravou com o `snow`: se o Dart chega aos mesmos, os dois
/// se entendem.
void main() {
  final vectors = jsonDecode(
    File('../rust/crates/egeon-core/fixtures/remote/noise.json')
        .readAsStringSync(),
  ) as Map<String, Object?>;
  String text(String name) => vectors[name]! as String;
  Uint8List bytes(String name) => decodeKey(text(name));
  final prologue = remotePrologue(text('room'), text('device'));

  for (final kind in ['pair', 'session']) {
    test('o aperto de mão é o do snow: $kind', () async {
      final wire = vectors[kind]! as Map<String, Object?>;
      final phone = kind == 'pair'
          ? await NoiseHandshake.pairing(
              private: bytes('phone'),
              remote: bytes('desk_public'),
              prologue: prologue,
              secret: bytes('secret'),
              ephemeral: bytes('phone_ephemeral'),
            )
          : await NoiseHandshake.session(
              private: bytes('phone'),
              remote: bytes('desk_public'),
              prologue: prologue,
              ephemeral: bytes('phone_ephemeral'),
            );
      expect(encodeKey(await phone.first()), wire['first']);
      final tunnel = await phone.finish(decodeKey(wire['second']! as String));
      final up = wire['up']! as List<Object?>;
      expect(encodeKey(tunnel.up.seal(utf8.encode('sobe'))), up[0]);
      expect(encodeKey(tunnel.up.seal(utf8.encode('de novo'))), up[1]);
      final down = decodeKey(wire['down']! as String);
      expect(utf8.decode(tunnel.down.open(down)), 'desce');
      // Repetida pelo relay, a mensagem não abre.
      expect(() => tunnel.down.open(down), throwsA(isA<NoiseBroken>()));
    });

    test('resposta mexida não completa: $kind', () async {
      final wire = vectors[kind]! as Map<String, Object?>;
      final phone = await NoiseHandshake.session(
        private: bytes('phone'),
        remote: bytes('desk_public'),
        prologue: prologue,
        ephemeral: bytes('phone_ephemeral'),
      );
      await phone.first();
      final answer = decodeKey(wire['second']! as String)..[40] ^= 1;
      await expectLater(phone.finish(answer), throwsA(isA<NoiseBroken>()));
    });
  }

  test('a prova ao relay é a que ele confere', () async {
    final relay = jsonDecode(
      File('../relay/protocol/fixtures/vectors.json').readAsStringSync(),
    ) as Map<String, Object?>;
    String text(String name) => relay[name]! as String;
    final identity = decodeKey(text('identity'));
    expect(await identityPublic(identity), text('device'));
    expect(
      await proveVisit(identity, text('room'), text('challenge')),
      text('signature_visit'),
    );
    expect(await ticketOf(decodeKey(text('secret'))), text('ticket'));
  });
}
