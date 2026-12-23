/// O mapa dos ícones de arquivo e pasta da extensão Material Icon Theme do VS
/// Code (decisão 97), lido de `assets/file_icons/manifest.json`, que
/// `third_party/material-icon-theme/generate.py` grava.
///
/// Resolve como o VS Code: nome exato do arquivo, depois a extensão mais
/// longa (`a.test.ts` tenta `test.ts` antes de `ts`), depois o genérico.
/// Nome e extensão sem diferença de caixa.
final class FileIconTheme {
  const FileIconTheme({
    required this.file,
    required this.folder,
    required this.folderOpen,
    this.fileNames = const {},
    this.fileExtensions = const {},
    this.folderNames = const {},
    this.folderNamesOpen = const {},
  });

  factory FileIconTheme.fromMap(Map<String, Object?> map) {
    Map<String, String> names(String key) =>
        (map[key] as Map<String, Object?>? ?? const {}).cast<String, String>();
    return FileIconTheme(
      file: map['file']! as String,
      folder: map['folder']! as String,
      folderOpen: map['folderOpen']! as String,
      fileNames: names('fileNames'),
      fileExtensions: names('fileExtensions'),
      folderNames: names('folderNames'),
      folderNamesOpen: names('folderNamesOpen'),
    );
  }

  final String file;
  final String folder;
  final String folderOpen;
  final Map<String, String> fileNames;
  final Map<String, String> fileExtensions;
  final Map<String, String> folderNames;

  /// Só as pastas abertas que não são a fechada com `-open`.
  final Map<String, String> folderNamesOpen;

  /// O nome do ícone (o SVG em `assets/file_icons/icons/<nome>.svg`) do
  /// último segmento de [path].
  String iconFor(String path, {bool folder = false, bool open = false}) {
    final name = _name(path).toLowerCase();
    if (folder) {
      if (open) {
        if (folderNamesOpen[name] case final icon?) return icon;
        if (folderNames[name] case final icon?) return '$icon-open';
        return folderOpen;
      }
      return folderNames[name] ?? this.folder;
    }
    if (fileNames[name] case final icon?) return icon;
    for (
      var dot = name.indexOf('.');
      dot >= 0;
      dot = name.indexOf('.', dot + 1)
    ) {
      if (fileExtensions[name.substring(dot + 1)] case final icon?) return icon;
    }
    return file;
  }

  static String _name(String path) {
    var end = path.length;
    while (end > 0 && path[end - 1] == '/') {
      end--;
    }
    if (end == 0) return '';
    return path.substring(path.lastIndexOf('/', end - 1) + 1, end);
  }
}
