import 'package:flutter/services.dart';

/// O número no ícone do app (decisão 92). Quem conta é o core Rust; aqui só se
/// escreve no Dock.
abstract interface class DockBadge {
  /// Zero tira o número.
  Future<void> show(int count);
}

class ChannelDockBadge implements DockBadge {
  const ChannelDockBadge();

  static const _channel = MethodChannel('egeon/dock');

  @override
  Future<void> show(int count) async {
    try {
      await _channel.invokeMethod<void>('badge', count);
    } on MissingPluginException {
      // O Windows ainda não escreve no ícone.
    }
  }
}
