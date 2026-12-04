import 'dart:io';
import 'dart:typed_data';

/// Grava o PNG no caminho que o core mandou, criando as pastas. É o único lugar
/// que escreve imagem em disco.
Future<void> writePng(String path, Uint8List bytes) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsBytes(bytes);
}

/// Grava a imagem solta sem arquivo (print arrastado) no temporário e devolve o
/// caminho; nulo se não deu para gravar. Em rascunho, como o drop do terminal
/// no core Rust: `~/.egeon` é para ser lido à mão.
Future<String?> saveDroppedPng(Uint8List bytes) async {
  final now = DateTime.now().millisecondsSinceEpoch;
  final path = [
    Directory.systemTemp.path,
    'egeon-chat-drop',
    'drop-$now.png',
  ].join(Platform.pathSeparator);
  try {
    await writePng(path, bytes);
    return path;
  } on FileSystemException {
    return null;
  }
}
