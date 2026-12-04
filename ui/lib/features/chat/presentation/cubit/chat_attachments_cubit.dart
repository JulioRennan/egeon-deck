import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';

part 'chat_attachments_state.dart';

/// Os arquivos soltos na conversa, esperando o enviar. O core Rust não guarda
/// anexo de mensagem: os caminhos saem no texto, como o terminal os recebe ao
/// soltar, e o agente lê o arquivo pelo caminho.
class ChatAttachmentsCubit extends Cubit<ChatAttachmentsState> {
  ChatAttachmentsCubit({required this._savePng})
    : super(const AttachmentsNone());

  final Future<String?> Function(Uint8List png) _savePng;

  /// Soltar de novo o mesmo arquivo não o anexa duas vezes.
  void add(List<String> paths) => _emit(
    {
      ...state.paths,
      for (final path in paths)
        if (path.isNotEmpty) path,
    }.toList(),
  );

  /// Imagem sem arquivo: vira um PNG no temporário, para ter caminho.
  Future<void> addPng(Uint8List png) async {
    final path = await _savePng(png);
    if (path != null && !isClosed) add([path]);
  }

  void remove(String path) => _emit([
    for (final p in state.paths)
      if (p != path) p,
  ]);

  /// O que o enviar manda: o texto e, numa linha embaixo, os caminhos. Os
  /// anexos saem com ele.
  String take(String text) {
    final typed = text.trim();
    final paths = state.paths.map(_quoted).join(' ');
    _emit(const []);
    return [typed, paths].where((part) => part.isNotEmpty).join('\n\n');
  }

  void _emit(List<String> paths) {
    if (isClosed) return;
    emit(paths.isEmpty ? const AttachmentsNone() : AttachmentsReady(paths));
  }

  /// Caminho como se digita, com as aspas só quando precisa — a mesma regra do
  /// drop no terminal (`terminal/drop.rs`): quem lê é um modelo, e aspas sem
  /// motivo são ruído.
  static String _quoted(String path) {
    if (RegExp(r'^[A-Za-z0-9_\-./@%+=:,]+$').hasMatch(path)) return path;
    return "'${path.replaceAll("'", r"'\''")}'";
  }
}
