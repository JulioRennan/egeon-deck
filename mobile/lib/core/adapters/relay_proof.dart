import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// O que o celular prova ao relay, como `egeon_relay_protocol` confere: quem
/// ele é e, no pareamento, que leu o QR.

String encodeKey(List<int> bytes) =>
    base64Url.encode(bytes).replaceAll('=', '');

/// Lança [FormatException] em texto que não é base64url.
Uint8List decodeKey(String text) => base64Url.decode(base64Url.normalize(text));

Future<String> identityPublic(Uint8List seed) async {
  final pair = await Ed25519().newKeyPairFromSeed(seed);
  return encodeKey((await pair.extractPublicKey()).bytes);
}

Future<String> proveVisit(Uint8List seed, String room, String challenge) async {
  final signature = await Ed25519().sign(
    utf8.encode('egeon-relay/1 visit\n$room\n$challenge'),
    keyPair: await Ed25519().newKeyPairFromSeed(seed),
  );
  return encodeKey(signature.bytes);
}

/// Sai do segredo do QR por uma via só: o relay o confere sem chegar ao
/// segredo.
Future<String> ticketOf(Uint8List secret) async {
  final hash = await Sha256().hash([
    ...utf8.encode('egeon-relay/1 ticket\n'),
    ...secret,
  ]);
  return encodeKey(hash.bytes);
}

/// Prende a conversa à sala e ao aparelho: um relay que troque as pontas não
/// completa o aperto de mão.
Uint8List remotePrologue(String room, String device) =>
    utf8.encode('egeon-remote/1\n$room\n$device');
