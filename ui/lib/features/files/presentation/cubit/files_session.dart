import 'package:flutter/foundation.dart';

/// Um buffer não salvo: o texto e a versão do disco em que ele se baseia.
typedef FileBuffer = ({String text, String base});

/// O que a tela dos arquivos guarda entre a troca canvas ↔ chat ↔ arquivos:
/// os buffers não salvos e as pastas abertas da árvore. Único na casca: os
/// cubits de arquivo nascem e morrem a cada troca de modo, e o buffer não pode
/// ir junto.
class FilesSession {
  final _buffers = <(String, String), FileBuffer>{};
  final _expanded = <String, Set<String>>{};

  /// Muda quando um arquivo ganha ou perde o buffer não salvo (o ponto na
  /// aba de quem não está ativo).
  final unsaved = ValueNotifier<int>(0);

  FileBuffer? buffer(String workbenchId, String path) =>
      _buffers[(workbenchId, path)];

  void keep(String workbenchId, String path, FileBuffer buffer) {
    final fresh = !_buffers.containsKey((workbenchId, path));
    _buffers[(workbenchId, path)] = buffer;
    if (fresh) unsaved.value++;
  }

  void drop(String workbenchId, String path) {
    if (_buffers.remove((workbenchId, path)) != null) unsaved.value++;
  }

  /// Os caminhos com buffer não salvo numa bancada (o ponto na aba).
  Set<String> dirty(String workbenchId) => {
    for (final k in _buffers.keys)
      if (k.$1 == workbenchId) k.$2,
  };

  Set<String> expanded(String workbenchId) =>
      _expanded.putIfAbsent(workbenchId, () => {});
}
