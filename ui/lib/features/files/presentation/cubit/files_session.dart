import 'dart:async';

import 'package:flutter/foundation.dart';

/// Um buffer não salvo: o texto e a versão do disco em que ele se baseia.
typedef FileBuffer = ({String text, String base});

/// Um buffer que ganhou texto novo ou foi descartado, e o cubit que o mexeu.
typedef FileBufferChange = ({String workbenchId, String path, Object? by});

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

  final _changes = StreamController<FileBufferChange>.broadcast(sync: true);

  /// Cada buffer que mudou e quem mudou: o mesmo arquivo aberto nos dois
  /// grupos tem um cubit em cada, e um segue o que o outro digita.
  Stream<FileBufferChange> get changes => _changes.stream;

  FileBuffer? buffer(String workbenchId, String path) =>
      _buffers[(workbenchId, path)];

  void keep(String workbenchId, String path, FileBuffer buffer, {Object? by}) {
    final fresh = !_buffers.containsKey((workbenchId, path));
    _buffers[(workbenchId, path)] = buffer;
    if (fresh) unsaved.value++;
    _changes.add((workbenchId: workbenchId, path: path, by: by));
  }

  void drop(String workbenchId, String path, {Object? by}) {
    if (_buffers.remove((workbenchId, path)) == null) return;
    unsaved.value++;
    _changes.add((workbenchId: workbenchId, path: path, by: by));
  }

  /// Os caminhos com buffer não salvo numa bancada (o ponto na aba).
  Set<String> dirty(String workbenchId) => {
    for (final k in _buffers.keys)
      if (k.$1 == workbenchId) k.$2,
  };

  /// O texto que está indo ao disco, por arquivo: o eco da gravação chega a
  /// todas as abas dele antes da resposta, e nenhuma pode tomá-lo por
  /// conflito.
  final writing = <(String, String), String>{};

  Set<String> expanded(String workbenchId) =>
      _expanded.putIfAbsent(workbenchId, () => {});
}
