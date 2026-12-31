import 'package:flutter/services.dart';

/// O que o menu Editar manda ao responder da janela do macOS. Existe para a
/// página web (a `WKWebView` copia, cola e desfaz pela cadeia do AppKit, não
/// por teclas do Flutter); campos de texto e terminal tratam as próprias teclas
/// em Dart, antes de o menu ver o atalho.
enum EditAction { undo, redo, cut, copy, paste, selectAll }

abstract interface class NativeEdit {
  Future<void> send(EditAction action);

  /// Manda à página web, se é ela que está com o teclado; `false`, não é.
  Future<bool> sendToPage(EditAction action);
}

class ChannelNativeEdit implements NativeEdit {
  const ChannelNativeEdit();

  static const _channel = MethodChannel('egeon/edit');

  @override
  Future<void> send(EditAction action) => _invoke('send', action);

  @override
  Future<bool> sendToPage(EditAction action) => _invoke('sendToPage', action);

  Future<bool> _invoke(String method, EditAction action) async {
    try {
      return await _channel.invokeMethod<bool>(method, action.name) ?? false;
    } on PlatformException {
      // Sem responder que aceite a ação, não há nada a fazer.
      return false;
    } on MissingPluginException {
      // Fora do macOS não há cadeia de responders.
      return false;
    }
  }
}
