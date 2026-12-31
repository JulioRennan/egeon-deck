import 'dart:convert';
import 'dart:io';

import 'package:egeon_client/core/adapters/egeon_socket_client.dart';

/// O catálogo do core (decisão 131), lido do arquivo que ele mesmo gera: o que
/// não é público o celular não pode pedir, e o computador de verdade recusa.
abstract final class PublicCatalog {
  static final Map<String, Object?> _operations =
      (jsonDecode(File('../docs/api/asyncapi.json').readAsStringSync())
              as Map<String, Object?>)['operations']!
          as Map<String, Object?>;

  static bool _public(Object? operation) =>
      operation is Map && operation['x-egeon-audience'] == 'public';

  /// Os tópicos públicos, com `<nome>` valendo um pedaço qualquer.
  static final List<RegExp> _topics = [
    for (final MapEntry(:key, :value) in _operations.entries)
      if (key.startsWith('topic_') && _public(value))
        if (RegExp('assina `([^`]+)`')
                .firstMatch((value! as Map)['description'] as String)
            case final found?)
          RegExp('^${found[1]!.replaceAll(RegExp('<[^>]+>'), '[^/]+')}\$'),
  ];

  /// O que [message] pede e o celular não pode; nulo se pode.
  static String? refusal(EgeonMessage message) {
    final cmd = message['cmd']! as String;
    if (!_public(_operations[cmd])) return cmd;
    if (cmd != 'subscribe') return null;
    final topic = message['topic']! as String;
    return _topics.any((known) => known.hasMatch(topic)) ? null : topic;
  }
}
