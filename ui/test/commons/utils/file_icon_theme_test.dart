import 'dart:convert';
import 'dart:io';

import 'package:egeon_deck/commons/utils/file_icon_theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// O mapa dos ícones (decisão 97), lido do manifesto que o generate.py grava:
/// nome exato vence a extensão, a extensão mais longa vence a curta, pasta
/// tem ícone aberto e fechado, e o resto cai no genérico.
void main() {
  final manifest =
      jsonDecode(File('assets/file_icons/manifest.json').readAsStringSync())
          as Map<String, Object?>;
  final theme = FileIconTheme.fromMap(manifest);

  test('nome exato vence a extensão, sem diferença de caixa', () {
    expect(theme.iconFor('docker-compose.yml'), 'docker');
    expect(theme.iconFor('deploy/Dockerfile'), 'docker');
    expect(theme.iconFor('README.md'), 'readme');
    expect(theme.iconFor('notes.md'), 'markdown');
    expect(theme.iconFor('.gitignore'), 'git');
    expect(theme.iconFor('ui/package.json'), 'nodejs');
    expect(theme.iconFor('other.json'), 'json');
  });

  test('extensão composta antes da simples', () {
    expect(theme.iconFor('src/types.d.ts'), 'typescript-def');
    expect(theme.iconFor('cart.test.ts'), 'test-ts');
    expect(theme.iconFor('cart.ts'), 'typescript');
    expect(theme.iconFor('MAIN.RS'), 'rust');
    // Sem nome próprio no mapa da extensão: pela extensão.
    expect(theme.iconFor('rust/Cargo.toml'), 'toml');
    expect(theme.iconFor('ui/pubspec.yaml'), 'yaml');
  });

  test('pasta: pelo nome, aberta e fechada', () {
    expect(theme.iconFor('src', folder: true), 'folder-src');
    expect(
      theme.iconFor('ui/lib/', folder: true, open: true),
      'folder-lib-open',
    );
    expect(theme.iconFor('.github', folder: true), 'folder-github');
    expect(theme.iconFor('coisas', folder: true), 'folder');
    expect(theme.iconFor('coisas', folder: true, open: true), 'folder-open');
  });

  test('sem nada que case, o genérico', () {
    expect(theme.iconFor('sem-extensao'), 'file');
    expect(theme.iconFor('a.extensao-que-nao-existe'), 'file');
    expect(theme.iconFor(''), 'file');
  });

  test('a aberta que não segue o "-open" vence a regra', () {
    const custom = FileIconTheme(
      file: 'file',
      folder: 'folder',
      folderOpen: 'folder-open',
      folderNames: {'x': 'folder-x'},
      folderNamesOpen: {'x': 'folder-x-aberta'},
    );
    expect(custom.iconFor('x', folder: true, open: true), 'folder-x-aberta');
  });

  test('todo ícone do manifesto tem o seu SVG', () {
    final svgs = {
      for (final f in Directory('assets/file_icons/icons').listSync())
        f.uri.pathSegments.last,
    };
    final names = <String>{
      theme.file,
      theme.folder,
      theme.folderOpen,
      ...theme.fileNames.values,
      ...theme.fileExtensions.values,
      ...theme.folderNames.values,
      for (final f in theme.folderNames.values) '$f-open',
      ...theme.folderNamesOpen.values,
    };
    expect(names.where((n) => !svgs.contains('$n.svg')), isEmpty);
    expect(manifest['version'], isNotEmpty);
  });
}
